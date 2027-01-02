<* The assets of an app: the files that have a meta file, and the loaders of each asset type. *>
module magic::assets;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

// --- Constants and faults ---

<* What the name of a meta file has after the name of its asset file. *>
const String META_EXT = ".meta";

// --- Types ---

<*
 The assets of an app. A file is an asset when it has a meta file, such as `Brass.material.meta` for `Brass.material`:

     { "id": 300085 }

 The type of the handle and the extension of the file give the loader. A meta file can also have a `"type"`, such as
 `"Texture"`, and the file then loads only for a handle of that type.

 An id is a number from 1 to 9223372036854775807, the largest one that the JSON parser reads. To use an asset, call
 `assets::try_load`, `assets::try_get` and `assets::unload`.
*>
struct Registry
{
    Allocator allocator; // Gives the memory of each asset.
    platform::FileSystem* files; // Not owned.
    debug::Log* log; // Not owned.
    events::Registry* events; // Gets each `events::AssetChange`. Null for none. Not owned.
    graphics::ShaderCompiler* shader_compiler; // Null for none. Not owned.
    HashMap{ulong, assets::File} by_id;
    List{assets::Loader} loaders; // The last one that can read a file loads it.
    List{assets::BakeStep} bake_steps; // In the order in which they run.
    List{assets::TraitType} trait_types; // The ones that a meta file can name.
    ulong last_version; // The last version that an asset got.
    uint running_loads; // The number of loads that run now. An asset can load the assets that it needs.
    uint running_unloads; // The number of unloads that run now.
    String cache_folder; // Of the baked assets. Empty for no cache. Not owned.
    bool loads_nothing; // For an app that only bakes: it must not bake an asset one more time to load it.
}

<* What the registry can do with a file. *>
enum FileState : char @private
{
    UNLOADED, // It loads for its next user, or for the users that it has at their next `try_get`.
    LOADING, // The old asset is there during a reload.
    LOADED,
    FAILED, // It does not load again before `retry_failed`.
    MISSING, // The file is gone. The entry stays for its users.
}

<* A file with a meta file, and its asset while that is loaded. *>
struct File @private
{
    String path; // Empty if it is MISSING. Owned.
    String meta_type; // The type in the meta file, which has no module. Empty if that has none. Owned.
    String asset_type; // The type name of the handles of its users. Empty while it has no user. Owned.
    void* asset; // Null while it is not loaded, which can be true of a file that has users. Owned.
    FileTrait* traits; // The ones that somebody asked for. Owned.
    ulong whole; // The id of the asset that it is a part of.
    uint part; // The number of the part. 0 for the asset of the file itself.
    String[] needs; // The path of each file that its baked data is made of. Empty if nothing baked it. Owned.
    usz users;
    ulong version; // New after each load.
    assets::FileState state;
}

// --- Public API ---

<*
 Registers the loaders of the engine and finds each asset below `folder`. It loads none.

 @param [&inout] self
 @param [&inout] files : "must stay in memory until the registry is free"
 @param [&inout] log : "must stay in memory until the registry is free"
 @param folder : "empty for an app with no assets"
 @param [inout] events : "gets each `events::AssetChange`; must stay in memory until the registry is free, or null"
 @param [inout] shader_compiler : "must stay in memory until the registry is free, or null"
 @param cache_folder : "gets the baked assets; empty for none; must stay in memory until the registry is free"
*>
fn void Registry.init(
    &self,
    Allocator allocator,
    platform::FileSystem* files,
    debug::Log* log,
    String folder,
    events::Registry* events = null,
    graphics::ShaderCompiler* shader_compiler = null,
    String cache_folder = ""
)
{
    *self = {
        .allocator = allocator,
        .files = files,
        .log = log,
        .events = events,
        .shader_compiler = shader_compiler,
        .cache_folder = cache_folder,
    };
    self.by_id.init(allocator);
    self.loaders.init(allocator, 0);
    self.bake_steps.init(allocator, 0);
    self.trait_types.init(allocator, 0);
    // The first ones, so that a loader of a gem wins over them.
    self.register_loader(assets::model_loader());
    self.register_loader(assets::material_loader());
    self.register_loader(assets::domain_loader());
    self.register_loader(assets::shader_loader());
    self.register_loader(assets::texture_loader());

    if (!folder.len || !files.has_dir(folder)) return;
    @pool()
    {
        foreach (name : files.read_dir(tmem, folder, META_EXT, recursive: true))
        {
            if (!name.ends_with(META_EXT)) continue;
            String path = string::tformat("%s/%s", folder, name);
            path = path[:path.len - META_EXT.len];
            if (files.has_file(path))
            {
                (void)self.add_file(path); // The log says why it is not an asset.
                continue;
            }
            log.error("'%s%s' has no asset file beside it.", path, META_EXT);
        }
    };
    log.trace("Found %d assets in '%s'.", self.by_id.len(), folder);
}

<*
 Frees each asset, also one that has users.

 @param [&inout] self
*>
fn void Registry.free(&self)
{
    self.by_id.@each_entry(; entry)
    {
        self.drop_asset(&entry.value);
    };
    // Not in the loop before, because an asset can unload an asset that comes earlier.
    self.by_id.@each_entry(; entry)
    {
        entry.value.path.free(self.allocator);
        entry.value.meta_type.free(self.allocator);
        entry.value.asset_type.free(self.allocator);
        entry.value.free_needs(self.allocator);
        entry.value.free_traits(self.allocator);
    };
    self.by_id.free();
    self.loaders.free();
    self.bake_steps.free();
    self.trait_types.free();
}

<*
 Adds `loader`, which wins over each loader before it that reads the same extension for the same type. The assets in
 use that it can read load again with it at the next `try_get`. A gem calls `Gem.register_asset_loader`.

 @param [&inout] self
 @return "false if a loader calls this"
 @require loader.load != null
*>
fn bool Registry.register_loader(&self, assets::Loader loader)
{
    // The asset that loads now would get the `unload` of the new loader.
    if (self.running_loads || self.running_unloads)
    {
        self.log.error("The loader of '%s' is not registered during a load or a free.", loader.name);
        return false;
    }

    self.retry_failed(); // One of them can need an asset that the loader reads.
    self.by_id.@each_entry(; entry)
    {
        assets::File* file = &entry.value;
        if (file.asset_type == loader.name && loader.can_read(file.path))
        {
            self.drop_asset(file);
        }
    };
    self.loaders.push(loader);
    return true;
}

<*
 Removes `loader`, and frees the assets that it loaded. A loader before it that can read them loads them again at the
 next `try_get`.

 @param [&inout] self
 @require !self.running_loads && !self.running_unloads : "a loader must not remove a loader"
*>
fn void Registry.unregister_loader(&self, assets::Loader loader)
{
    foreach_r (i, &registered : self.loaders)
    {
        if (!registered.is_same(&loader)) continue;
        self.retry_failed();
        self.by_id.@each_entry(; entry)
        {
            if (self.loader_of(&entry.value) == registered)
            {
                self.drop_asset(&entry.value);
            }
        };
        self.loaders.remove_at(i);
        return;
    }
}

<*
 Does what a change of a file in the folder of the assets needs: for the asset of the file, and for each asset that is
 made of the file, such as a shader that includes it.

 @param [&inout] self
 @param path : "of an asset file, a meta file or a different file"
*>
fn void Registry.update(&self, String path, platform::FileChange change)
{
    switch (change)
    {
        case ADDED: self.register(path);
        case CHANGED: self.reload(path);
        case REMOVED: self.unregister(path);
    }
    self.reload_users_of(path);
}

<*
 Adds the asset whose file or meta file is at `path`, if both are there. An asset that has users, such as one whose file
 has a new name, loads for them. Does nothing if the file is an asset, because each of the two files gives a call.

 @param [&inout] self
*>
fn void Registry.register(&self, String path)
{
    path = asset_path(path);
    if (self.id_of(path) || !self.has_files(path)) return;
    assets::File*? file = self.add_file(path);
    if (catch file) return;
    self.retry_failed(); // One of them can need this one.
    if (!self.refresh(file)) return;
    self.log.info("Found the asset '%s'.", path);
    self.fire_change(self.id_of(path), ADDED);
}

<*
 Frees the asset whose file or meta file is at `path`. It keeps its users, and is there again after `register`.

 @param [&inout] self
*>
fn void Registry.unregister(&self, String path) => @pool()
{
    ulong id = self.id_of(asset_path(path));
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return;
    self.lose_file(file);
    foreach (part : self.parts_of(id)) self.lose_file(part);
    self.log.info("The file of the asset %d is gone.", id);
    self.fire_change(id, REMOVED);
}

<*
 Loads the asset whose file or meta file is at `path` again, if it has users. A file that does not load keeps the old
 asset. A meta file with a new id is a different asset, and the users of the old one have none.

 @param [&inout] self
*>
fn void Registry.reload(&self, String path) => @pool()
{
    path = asset_path(path);
    ulong id = self.id_of(path);
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return self.register(path); // Such as after a person made its meta file right.
    Meta? meta = self.try_read_meta(path);
    if (catch meta) return;
    if (meta.id != id)
    {
        self.unregister(path);
        self.register(path);
        return;
    }

    self.retry_failed(); // One of them can need this one.
    self.set_type(file, meta.type);
    file.free_traits(self.allocator);
    bool was_loaded = file.asset != null;
    bool is_right = self.refresh(file);
    foreach (part : self.parts_of(id))
    {
        self.set_type(part, meta.type);
        if (!part.asset) continue;
        if (!part.has_meta_type(part.asset_type))
        {
            self.drop_asset(part);
            continue;
        }
        // With no user of the whole asset, nothing read the new file yet.
        assets::Loader* loader = self.loader_of(part);
        if (is_right && !file.users && loader) is_right = @ok(self.try_bake_with(tmem, loader, path));
        // The next `try_get` loads it, if the new file has it. A file with a mistake keeps the old ones.
        if (is_right) self.drop_asset(part);
    }
    if (is_right)
    {
        self.log.info("Asset file '%s' changed.", path);
        self.fire_change(id, CHANGED);
        return;
    }
    if (was_loaded && !file.asset) self.fire_change(id, REMOVED);
}

<*
 Gives the name of the file of the asset, such as `tree.glb`, for a message.

 @param [&in] self
 @return "not owned, valid until the file moves"
 @return? NOT_LOADED : "there is no such asset, or its file is gone"
*>
fn String? Registry.try_name_of(&self, ulong id)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return NOT_LOADED~;
    if (!file.path.len) return NOT_LOADED~;
    return file.path[(file.path.rindex_of_char('/') ?? -1) + 1..];
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

<* What the engine reads from a meta file. A loader can read more. *>
struct Meta
{
    ulong id;
    String type; // Empty for none. Not owned.
}

<*
 Gives the path of the asset file, also for the path of its meta file.

 @return "a part of `path`"
*>
fn String asset_path(String path) => path.ends_with(META_EXT) ? path[:path.len - META_EXT.len] : path;

<*
 Adds a file whose meta file is there. An entry that is MISSING gets the file, and keeps its users.

 @param [&inout] self
 @return "not owned, valid until the registry is free"
 @return? NOT_LOADED : "the file is not an asset; the log says why"
*>
fn assets::File*? Registry.add_file(&self, String path) => @pool()
{
    Meta meta = self.try_read_meta(path)!;
    if (!self.by_id.has_key(meta.id)) self.by_id.set(meta.id, { .state = MISSING });
    assets::File*? file = self.by_id.get_ref(meta.id);
    if (catch file) return NOT_LOADED~;
    if (file.state != MISSING)
    {
        if (self.has_file_of(file.path, meta.id))
        {
            self.log.error("'%s' is not an asset: '%s' has the id %d too.", path, file.path, meta.id);
            return NOT_LOADED~;
        }
        // It moved, or two meta files have each the id of the other one now.
        self.unregister(file.path);
        if (file.state != MISSING) return NOT_LOADED~; // A listener of the event registered it.
    }
    file.path = path.copy(self.allocator);
    file.state = UNLOADED;
    self.set_type(file, meta.type);
    foreach (part : self.parts_of(meta.id)) self.find_part(part, file);
    return file;
}

<*
 Says if the disk has an asset file at `path` with this id now.

 @param [&inout] self
*>
fn bool Registry.has_file_of(&self, String path, ulong id)
{
    return self.has_files(path) && (self.try_read_meta(path) ?? (Meta){}).id == id;
}

<* @param [&in] self *>
fn bool Registry.has_files(&self, String path) => @pool()
{
    return self.files.has_file(path) && self.files.has_file(string::tformat("%s%s", path, META_EXT));
}

<*
 Frees the asset of a file that is no longer its file. The entry stays for its users.

 @param [&inout] self
 @param [&inout] file
*>
fn void Registry.lose_file(&self, assets::File* file)
{
    self.drop_asset(file); // Before the path goes, because the path gives the loader.
    file.free_traits(self.allocator);
    file.path.free(self.allocator);
    file.path = {};
    file.state = MISSING;
}

<*
 @param [&inout] self
 @param [&inout] file
*>
fn void Registry.set_type(&self, assets::File* file, String type)
{
    file.meta_type.free(self.allocator);
    file.meta_type = type.copy(self.allocator);
}

<*
 Loads the asset again for the users that it has. If the file has a different type now, they lose the asset.

 @param [&inout] self
 @param [&inout] file
 @return "false if its users do not get the file; the log says why"
*>
fn bool Registry.refresh(&self, assets::File* file)
{
    if (!file.users) return true;
    if (file.has_meta_type(file.asset_type)) return @ok(self.try_load_again(file));
    self.drop_asset(file);
    self.log.error(
        "'%s' is a '%s' now, and its users have handles of a '%s'.",
        file.path,
        file.meta_type,
        file.asset_type
    );
    return false;
}

<* @param [&in] self *>
fn void Registry.fire_change(&self, ulong id, platform::FileChange change)
{
    if (self.events) self.events.fire(self, (events::AssetChange){ id, change });
}

<*
 Reads the meta file of the asset file at `path`, or logs what is wrong with it.

 @param [&inout] self
 @return "with a type from the temporary allocator"
 @return? NOT_LOADED
*>
fn Meta? Registry.try_read_meta(&self, String path)
{
    String meta = string::tformat("%s%s", path, META_EXT);
    String? text = self.files.try_read_text(tmem, meta);
    if (catch text)
    {
        self.log.error("'%s' did not read, so the app does not use it.", meta);
        return NOT_LOADED~;
    }
    Object*? root = json::tparse(text);
    if (catch err = root)
    {
        self.log.error("'%s' is not JSON, so the app does not use it: %s.", meta, err);
        return NOT_LOADED~;
    }
    ulong id = root.is_map() ? (try_get_id(root) ?? 0) : 0;
    if (!id)
    {
        self.log.error("'%s' must have an \"id\" of 1 or more, so the app does not use it.", meta);
        return NOT_LOADED~;
    }
    if (!root.has_key("type")) return { id, "" };
    String? type = root.get_string("type");
    if (catch type)
    {
        self.log.error("'%s' has a \"type\" that is not a text, so the app does not use it.", meta);
        return NOT_LOADED~;
    }
    return { id, type };
}

<*
 Gives the id of the asset whose file is at `path`, or 0.

 @param [&in] self
*>
fn ulong Registry.id_of(&self, String path)
{
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.path == path && !entry.value.part) return entry.key;
    };
    return 0;
}

<*
 Lets the next user of each file that failed load it again. All of them, because a file can have failed for a different
 one that it needs.

 @param [&inout] self
*>
fn void Registry.retry_failed(&self)
{
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.state == FAILED) entry.value.state = UNLOADED;
    };
}

<*
 Gives what the log calls the file: its path, or its id if it is MISSING.

 @param [&in] self
 @return "can be from the temporary allocator"
*>
fn String File.label(&self, ulong id) => self.path.len ? self.path : string::tformat("asset %d", id);

<*
 Says if a load of the file can work for its users. A file that failed thus gives one line in the log, and not one for
 each entity that uses it.

 @param [&in] self
*>
fn bool File.can_load(&self)
{
    return (self.state == UNLOADED || self.state == LOADED) && (!self.users || self.has_meta_type(self.asset_type));
}

<*
 Gives the loader that loads `file` for its users, or null.

 @param [&in] self
 @param [&in] file
*>
fn assets::Loader* Registry.loader_of(&self, assets::File* file)
{
    foreach_r (&loader : self.loaders)
    {
        if (loader.name == file.asset_type && loader.can_read(file.path))
        {
            return loader;
        }
    }
    return null;
}

<*
 Says if a handle of the type `name` can use the file. The meta file has no module, so two types can have the type of
 the file, and a pointer of the wrong one reads memory that is not its own. The first user thus sets the type.

 @param [&in] self
 @param name : "with its module"
*>
fn bool File.can_be(&self, String name)
{
    return self.users ? self.asset_type == name : self.has_meta_type(name);
}

<*
 Says if the meta file lets the file be of the type `name`: it has no type, or the last part of `name`. Each type of C3
 is in a module, so its full name has a dot.

 @param [&in] self
*>
fn bool File.has_meta_type(&self, String name)
{
    return !self.meta_type.len || self.meta_type == name[(name.rindex_of_char('.') ?? -1) + 1..];
}

<*
 Gives the type of the file for the log: from its meta file, its users or a loader that reads its extension.

 @param [&in] self
 @param [&in] file
 @return "empty if nothing says it"
*>
fn String Registry.type_name_of(&self, assets::File* file)
{
    if (file.meta_type.len) return file.meta_type;
    if (file.users) return file.asset_type;
    foreach_r (&loader : self.loaders) if (loader.can_read(file.path)) return loader.name;
    return "";
}

<*
 Says if only loaders of different types than `name` read the file. If no loader reads it, its gem can load later.

 @param [&in] self
 @param [&in] file
*>
fn bool Registry.is_for_others(&self, assets::File* file, String name)
{
    bool is_read;
    foreach (&loader : self.loaders)
    {
        if (!loader.can_read(file.path)) continue;
        if (loader.name == name) return false;
        is_read = true;
    }
    return is_read;
}

<*
 Gives the id of a meta file. A negative number, a number with a fraction and a text are no id.

 @param [&inout] root
 @return? NOT_FOUND
*>
fn ulong? try_get_id(Object* root)
{
    Object* id = root.get("id")!;
    if (!id.is_int() || id.i < 0) return NOT_FOUND~;
    return (ulong)id.i;
}
