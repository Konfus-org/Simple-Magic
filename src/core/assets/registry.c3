<* The assets of an app: the files that have a meta file, and the serializers of each asset type. *>
module magic::assets;
import std::collections::map, std::collections::object, std::encoding::json, magic;

// --- Constants and faults ---

<* What the name of a meta file has after the name of its asset file. *>
const String META_EXT = ".meta";

// --- Types ---

<*
 The assets of an app. A file is an asset when it has a meta file, such as `Brass.material.meta` for `Brass.material`:

     { "id": 300085 }

 The type of the handle and the extension of the file give the serializer.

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
    utils::NameRegistry{assets::Serializer} serializers; // The last one that can read a file loads it.
    utils::NameRegistry{assets::Baker} bakers; // In the order in which they run.
    utils::NameRegistry{assets::TraitType} trait_types; // The ones that a meta file can name.
    String folder; // Of what a person made. Empty for an app with no assets. Not owned.
    String baked_folder; // What the baker writes. Not owned.
}

<* What the registry can do with a file. *>
enum FileState : char @private
{
    UNLOADED, // It loads for its next user, or for the users that it has at their next `try_get`.
    LOADING, // The old asset is there during a reload.
    BAKING,
    UNLOADING, // The serializer frees an asset of the file.
    LOADED,
    FAILED, // It does not load again before `retry_failed`.
    MISSING, // The file is gone. The entry stays for its users.
}

<* A file with a meta file, and its asset while that is loaded. *>
struct File @private
{
    String path; // Empty if it is MISSING. Owned.
    utils::TypeId asset_type; // Of the handles of its users. `NO_TYPE` while it has no user.
    void* asset; // Null while it is not loaded, which can be true of a file that has users. Owned.
    FileTrait* traits; // The ones that somebody asked for. Owned.
    usz users; // The number of `load` calls, entities and assets that need it now. The asset is free at 0.
    ulong version; // The number of its loads.
    assets::FileState state;
}

// --- Public API ---

<*
 Registers the serializers of the engine and finds each asset below `folder`. It loads none.

 @param [&inout] self
 @param [&inout] files : "must stay in memory until the registry is free"
 @param [&inout] log : "must stay in memory until the registry is free"
 @param folder : "empty for an app with no assets"
 @param [inout] events : "gets each `events::AssetChange`; must stay in memory until the registry is free, or null"
 @param [inout] shader_compiler : "must stay in memory until the registry is free, or null"
 @param baked_folder : "gets the baked assets; must stay in memory until the registry is free"
*>
fn void Registry.init(
    &self,
    Allocator allocator,
    platform::FileSystem* files,
    debug::Log* log,
    String folder,
    events::Registry* events = null,
    graphics::ShaderCompiler* shader_compiler = null,
    String baked_folder = "Baked"
)
{
    *self = {
        .allocator = allocator,
        .files = files,
        .log = log,
        .events = events,
        .shader_compiler = shader_compiler,
        .folder = folder,
        .baked_folder = baked_folder,
    };
    self.by_id.init(allocator);
    self.serializers.init(allocator);
    self.bakers.init(allocator);
    self.trait_types.init(allocator);
    // The first ones, so that a serializer of a gem wins over them.
    self.register_serializer(assets::model_serializer());
    self.register_serializer(assets::material_serializer());
    self.register_serializer(assets::domain_serializer());
    self.register_serializer(assets::shader_serializer());
    self.register_serializer(assets::texture_serializer());
    self.register_baker(assets::shader_baker());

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
        entry.value.free_traits(self.allocator);
    };
    self.by_id.free();
    self.serializers.free();
    self.bakers.free();
    self.trait_types.free();
}

<*
 Adds `serializer`, which wins over each serializer before it that reads the same extension for the same type. The
 assets in use that it can read load again with it at the next `try_get`. A gem calls `Gem.register_asset_serializer`.

 @param [&inout] self
 @return "false if a serializer calls this, or if a different type has the same type id"
 @require serializer.load != null
*>
fn bool Registry.register_serializer(&self, assets::Serializer serializer)
{
    // The asset that loads now would get the `unload` of the new serializer.
    if (self.is_busy())
    {
        self.log.error("The serializer of '%s' is not registered during a load or a free.", serializer.name);
        return false;
    }

    if (assets::Serializer* other = self.serializers.find_clash(&serializer))
    {
        self.log.error("The serializer of '%s' is not registered: '%s' has its type id.", serializer.name, other.name);
        return false;
    }

    self.retry_failed(); // One of them can need an asset that the serializer reads.
    self.by_id.@each_entry(; entry)
    {
        if (self.can_use(&serializer, &entry.value)) self.drop_asset(&entry.value);
    };
    self.serializers.register(serializer);
    return true;
}

<*
 Removes `serializer`, and frees the assets that it can load. A serializer before it that can read them loads them
 again at the next `try_get`.

 @param [&inout] self
 @require !self.is_busy() : "a serializer must not remove a serializer"
*>
fn void Registry.unregister_serializer(&self, assets::Serializer serializer)
{
    self.retry_failed();
    self.by_id.@each_entry(; entry)
    {
        if (self.can_use(&serializer, &entry.value)) self.drop_asset(&entry.value);
    };
    self.serializers.unregister(serializer);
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
    $if build::CAN_BAKE: self.reload_users_of(path); $endif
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
    if (!self.refresh_all(file)) return;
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
    $if build::CAN_BAKE: self.lose_added(id, 1); $endif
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
    ulong? new_id = self.try_read_id(path);
    if (catch new_id) return;
    if (new_id != id)
    {
        self.unregister(path);
        self.register(path);
        return;
    }

    self.retry_failed(); // One of them can need this one.
    file.free_traits(self.allocator);
    if (!self.refresh_all(file)) return;
    self.log.info("Asset file '%s' changed.", path);
    self.fire_change(id, CHANGED);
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
import std::collections::map, std::collections::object, std::encoding::json, magic;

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
    ulong id = self.try_read_id(path)!;
    if (!self.by_id.has_key(id)) self.by_id.set(id, { .state = MISSING });
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return NOT_LOADED~;
    if (file.state != MISSING)
    {
        if (self.has_file_of(file.path, id))
        {
            self.log.error("'%s' is not an asset: '%s' has the id %d too.", path, file.path, id);
            return NOT_LOADED~;
        }
        // It moved, or two meta files have each the id of the other one now.
        self.unregister(file.path);
        if (file.state != MISSING) return NOT_LOADED~; // A listener of the event registered it.
    }
    file.path = path.copy(self.allocator);
    file.state = UNLOADED;
    return file;
}

<*
 Says if the disk has an asset file at `path` with this id now.

 @param [&inout] self
*>
fn bool Registry.has_file_of(&self, String path, ulong id)
{
    return self.has_files(path) && (self.try_read_id(path) ?? 0) == id;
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
    self.drop_asset(file); // Before the path goes, because the path gives the serializer.
    file.free_traits(self.allocator);
    file.path.free(self.allocator);
    file.path = {};
    file.state = MISSING;
}

<*
 Loads the asset again for the users that it has.

 @param [&inout] self
 @param [&inout] file
 @return "false if its users do not get the file; the log says why"
*>
fn bool Registry.refresh(&self, assets::File* file) => !file.users || @ok(self.try_load_again(file));

<*
 Loads the asset again for its users, and the ones that a baker added for theirs.

 @param [&inout] self
 @param [&inout] file
 @return "false if the users do not get the file; the log says why"
*>
fn bool Registry.refresh_all(&self, assets::File* file)
{
    // With no user of the asset itself, no load bakes the file for the ones that a baker added.
    $if build::CAN_BAKE:
        if (!file.users && self.by_id.has_key(added_id(self.id_of(file.path), 1))) return @ok(bake(self, file.path));
    $endif
    return self.refresh(file);
}

<* @param [&in] self *>
fn void Registry.fire_change(&self, ulong id, platform::FileChange change)
{
    if (self.events) self.events.fire(self, (events::AssetChange){ id, change });
}

<*
 Gives the id in the meta file of the asset file at `path`, or logs what is wrong with it.

 @param [&inout] self
 @return? NOT_LOADED
*>
fn ulong? Registry.try_read_id(&self, String path)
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
    return id;
}

<*
 Gives the id of the asset whose file is at `path`, or 0.

 @param [&in] self
*>
fn ulong Registry.id_of(&self, String path)
{
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.path == path) return entry.key;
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
 Says if a serializer runs now. The serializers and the bakers must then stay as they are.

 @param [&in] self
*>
fn bool Registry.is_busy(&self)
{
    return self.has_state(LOADING) || self.has_state(BAKING) || self.has_state(UNLOADING);
}

<* @param [&in] self *>
fn bool Registry.has_state(&self, assets::FileState state)
{
    self.by_id.@each_entry(; entry) { if (entry.value.state == state) return true; };
    return false;
}

<*
 Gives what the log calls the file: its path, or its id if it is MISSING.

 @param [&in] self
 @return "can be from the temporary allocator"
*>
fn String File.label(&self, ulong id) => self.path.len ? self.path : string::tformat("asset %d", id);

<*
 Says if a load of the file can work. A file that failed thus gives one line in the log, and not one for each entity
 that uses it.

 @param [&in] self
*>
fn bool File.can_load(&self) => self.state == UNLOADED || self.state == LOADED;

<*
 Gives the serializer that loads `file` for its users, or null. A file that bakes has the serializer of the baked file.

 @param [&in] self
 @param [&in] file
*>
fn assets::Serializer* Registry.serializer_of(&self, assets::File* file) => @pool()
{
    assets::Serializer* serializer = self.reader_of(file.asset_type, file.path);
    if (!serializer) return null;
    return self.bakers.find(file.asset_type) ? self.baked_serializer_of(file.asset_type) : serializer;
}

<*
 Gives the last serializer of an asset type that can read `path`, or null.

 @param [&in] self
*>
fn assets::Serializer* Registry.reader_of(&self, utils::TypeId type, String path)
{
    foreach_r (&known : self.serializers.items) if (known.type == type && known.can_read(path)) return known;
    return null;
}

<*
 Says if the serializer reads the file, or what the baker makes of it.

 @param [&in] self
 @param [&in] serializer
 @param [&in] file
*>
fn bool Registry.can_use(&self, assets::Serializer* serializer, assets::File* file) => @pool()
{
    if (file.asset_type != serializer.type) return false;
    if (serializer.can_read(file.path)) return true;
    return self.bakers.find(file.asset_type) && serializer.can_read(baked_extension(serializer.name));
}

<*
 Says if a handle of the type can use the file. A pointer of the wrong type reads memory that is not its own, so
 the first user sets the type.

 @param [&in] self
*>
fn bool File.can_be(&self, utils::TypeId type) => !self.users || self.asset_type == type;

<*
 Gives the type of the file: from its users, or from the last serializer that reads its extension.

 @param [&in] self
 @param [&in] file
 @return "`NO_TYPE` if nothing says it"
*>
fn utils::TypeId Registry.type_of(&self, assets::File* file)
{
    if (file.asset_type != utils::NO_TYPE) return file.asset_type;
    foreach_r (&serializer : self.serializers.items) if (serializer.can_read(file.path)) return serializer.type;
    return utils::NO_TYPE;
}

<*
 Gives the name of an asset type for the log.

 @param [&in] self
*>
fn String Registry.name_of(&self, utils::TypeId type)
{
    assets::Serializer* serializer = self.serializers.find(type);
    return serializer ? serializer.name : "type with no serializer";
}

<*
 Says if only serializers of different types than `type` read the file. If no serializer reads it, its gem can load
 later.

 @param [&in] self
 @param [&in] file
*>
fn bool Registry.is_for_others(&self, assets::File* file, utils::TypeId type)
{
    bool is_read;
    foreach (&serializer : self.serializers.items)
    {
        if (!serializer.can_read(file.path)) continue;
        if (serializer.type == type) return false;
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
