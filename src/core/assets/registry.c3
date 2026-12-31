<* The assets of an app: the files that have a sidecar, and the loaders of each asset type. *>
module magic::assets;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

// --- Constants and faults ---

<* What the name of a sidecar has after the name of its asset file. *>
const String SIDECAR_EXT = ".meta";

// --- Types ---

<*
 The assets of an app. A file is an asset when it has a sidecar, such as `Brass.material.meta` for `Brass.material`:

     { "id": 300085 }

 The type of the handle and the extension of the file give the loader. A sidecar can also have a `"type"`, such as
 `"Texture"`, and the file then loads only for a handle of that type.

 An id is a number from 1 to 9223372036854775807, the largest one that the JSON parser reads. To use an asset, call
 `assets::try_load`, `assets::try_get` and `assets::unload`.
*>
struct Registry
{
    Allocator allocator; // Gives the memory of each asset.
    platform::FileSystem* files; // Not owned.
    debug::Log* log; // Not owned.
    events::Registry* events; // Gets ASSET_CHANGED. Null for none. Not owned.
    HashMap{ulong, assets::File} by_id;
    List{assets::Loader} loaders; // The last one that can read a file loads it.
    ulong versions; // The last version that a file got.
    uint loads; // The number of loads that run now. An asset can load the assets that it needs.
    uint frees; // The number of frees that run now.
}

<* A file with a sidecar, and its asset while that is loaded. *>
struct File @private
{
    String path; // Empty if the file is gone and the asset had an id before. Owned.
    String type; // The type in the sidecar, which has no module. Empty if the sidecar has none. Owned.
    String loaded_as; // The type name of the handles of its users. Empty while it has no user. Owned.
    void* asset; // Null while it is not loaded, which can be true of a file that has users. Owned.
    usz users;
    ulong version; // New after each load that worked, and when a file that failed can load again.
    ulong failed_version; // The version whose load failed. 0 for none.
    bool is_loading;
}

// --- Public API ---

<*
 Registers the loaders of the engine and finds each asset below `folder`. It loads none.

 @param [&inout] self
 @param [&inout] files : "must stay in memory until the registry is free"
 @param [&inout] log : "must stay in memory until the registry is free"
 @param folder : "empty for an app with no assets"
 @param [inout] events : "gets ASSET_CHANGED; must stay in memory until the registry is free, or null"
*>
fn void Registry.init(
    &self,
    Allocator allocator,
    platform::FileSystem* files,
    debug::Log* log,
    String folder,
    events::Registry* events = null
)
{
    *self = { .allocator = allocator, .files = files, .log = log, .events = events };
    self.by_id.init(allocator);
    self.loaders.init(allocator, 0);
    // The first ones, so that a loader of a gem wins over them.
    self.register(assets::model_loader());
    self.register(assets::material_loader());
    self.register(assets::domain_loader());

    if (!folder.len || !files.has_dir(folder)) return;
    @pool()
    {
        foreach (name : files.read_dir(tmem, folder, SIDECAR_EXT, recursive: true))
        {
            if (!name.ends_with(SIDECAR_EXT)) continue;
            self.add_file(string::tformat("%s/%s", folder, name));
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
        entry.value.type.free(self.allocator);
        entry.value.loaded_as.free(self.allocator);
    };
    self.by_id.free();
    self.loaders.free();
}

<*
 Adds `loader`, which wins over each loader before it that reads the same extension for the same type. The assets in
 use that it can read load again with it at the next `try_get`. A gem calls `Gem.register_asset_loader`.

 @param [&inout] self
 @return "false if a loader calls this"
 @require loader.load != null
*>
fn bool Registry.register(&self, assets::Loader loader)
{
    // The asset that loads now would get the free function of the new loader.
    if (self.loads || self.frees)
    {
        self.log.error("The loader of '%s' is not registered during a load or a free.", loader.name);
        return false;
    }

    self.retry_failed(); // One of them can need an asset that the loader reads.
    self.by_id.@each_entry(; entry)
    {
        assets::File* file = &entry.value;
        if (file.loaded_as == loader.name && loader.can_read(file.path))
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
 @require !self.loads && !self.frees : "a loader must not remove a loader"
*>
fn void Registry.unregister(&self, assets::Loader loader)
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
 Brings the asset of one file to what is on the disk now, and fires ASSET_CHANGED. `path` can also be a sidecar. The app
 calls it for each change in its asset folder.

 - An asset with no file or no sidecar is freed. It keeps its users, and is there again when its file comes back.
 - An asset with a new path keeps its users, because its id is the same.
 - A sidecar with a new id is a different asset, and the old one is freed.
 - A file that does not load keeps the old asset, and fires no event.

 @param [&inout] self
*>
fn void Registry.on_file_changed(&self, String path, platform::FileChange change) => @pool()
{
    bool is_sidecar = path.ends_with(SIDECAR_EXT);
    String asset_path = is_sidecar ? path[:path.len - SIDECAR_EXT.len] : path;
    String sidecar = is_sidecar ? path : string::tformat("%s%s", path, SIDECAR_EXT);

    ulong id = self.id_of(asset_path);
    // Not `change`, because an asset is two files and the other one can be gone too.
    if (!self.files.has_file(asset_path) || !self.files.has_file(sidecar))
    {
        if (id) self.remove_file(id);
        return;
    }
    if (id && is_sidecar)
    {
        Sidecar? now = self.try_read_sidecar(sidecar);
        if (catch now) return;
        if (now.id != id)
        {
            self.remove_file(id);
            id = 0;
        }
        else if (!self.set_type(id, now.type))
        {
            return;
        }
    }
    if (!id)
    {
        id = self.add_file(sidecar);
        if (!id) return;
        self.log.info("Found the asset '%s'.", asset_path);
        if (self.try_refresh(id)) self.report(id, ADDED);
        return;
    }
    self.log.info("Asset file '%s' changed.", path);
    if (self.try_refresh(id)) self.report(id, CHANGED);
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

<* What the engine reads from a sidecar. A loader can read more. *>
struct Sidecar
{
    ulong id;
    String type; // Empty for none. Not owned.
}

<*
 Adds the asset file of one sidecar, or logs why it is not an asset. An asset whose file is gone gets the new file.

 @param [&inout] self
 @return "the id of the asset, or 0"
*>
fn ulong Registry.add_file(&self, String sidecar) => @pool()
{
    Sidecar? found = self.try_read_sidecar(sidecar);
    if (catch found) return 0;

    String path = sidecar[:sidecar.len - SIDECAR_EXT.len];
    if (!self.files.has_file(path))
    {
        self.log.error("'%s' has no asset file beside it.", sidecar);
        return 0;
    }
    if (try other = self.by_id.get_ref(found.id))
    {
        if (other.path.len && self.files.has_file(other.path))
        {
            self.log.error("'%s' is not an asset: '%s' has the id %d too.", path, other.path, found.id);
            return 0;
        }
        self.drop_asset(other); // Before the new path, which can be for a different loader.
        other.path.free(self.allocator);
        other.path = path.copy(self.allocator);
        self.set_type(found.id, found.type);
        return found.id;
    }

    self.by_id.set(
        found.id,
        { .path = path.copy(self.allocator), .type = found.type.copy(self.allocator), .version = ++self.versions }
    );
    return found.id;
}

<*
 Frees the asset, whose file is gone. The entry stays for its users.

 @param [&inout] self
*>
fn void Registry.remove_file(&self, ulong id)
{
    assets::File* file = self.by_id.get_ref(id)!!;
    self.drop_asset(file); // Before the path goes, because the path gives the loader.
    self.log.info("The file of the asset '%s' is gone.", file.path);
    file.path.free(self.allocator);
    file.path = {};
    self.report(id, REMOVED);
}

<*
 Gives the asset the type of its sidecar. If it is a new one, the asset is freed, and a user with a handle of the old
 type does not get it back.

 @param [&inout] self
 @return "false if it has users of a different type, which the log then says"
*>
fn bool Registry.set_type(&self, ulong id, String type)
{
    assets::File* file = self.by_id.get_ref(id)!!;
    if (file.type == type) return true;
    self.drop_asset(file);
    file.type.free(self.allocator);
    file.type = type.copy(self.allocator);
    if (!file.users || file.has_type(file.loaded_as)) return true;
    self.log.error("'%s' is a '%s' now, and its users have handles of a '%s'.", file.path, type, file.loaded_as);
    return false;
}

<*
 Loads the asset again if it has users.

 @param [&inout] self
 @return "false if it did not load, which the log then says"
*>
fn bool Registry.try_refresh(&self, ulong id)
{
    assets::File* file = self.by_id.get_ref(id)!!;
    if (file.users) return @ok(self.try_replace(id, file.loaded_as));
    self.retry_failed();
    return true;
}

<*
 Fires ASSET_CHANGED.

 @param [&inout] self
*>
fn void Registry.report(&self, ulong id, platform::FileChange change)
{
    if (self.events) self.events.fire(self, { .code = ASSET_CHANGED, .data.asset = { id, change } });
}

<*
 Reads a sidecar, or logs what is wrong with it.

 @param [&inout] self
 @return "with a type from the temporary allocator"
 @return? NOT_LOADED
*>
fn Sidecar? Registry.try_read_sidecar(&self, String sidecar)
{
    String? text = self.files.try_read_text(tmem, sidecar);
    if (catch text)
    {
        self.log.error("'%s' did not read, so the app does not use it.", sidecar);
        return NOT_LOADED~;
    }
    Object*? root = json::tparse(text);
    if (catch err = root)
    {
        self.log.error("'%s' is not JSON, so the app does not use it: %s.", sidecar, err);
        return NOT_LOADED~;
    }
    ulong id = root.is_map() ? (try_get_id(root) ?? 0) : 0;
    if (!id)
    {
        self.log.error("'%s' must have an \"id\" of 1 or more, so the app does not use it.", sidecar);
        return NOT_LOADED~;
    }
    if (!root.has_key("type")) return { id, "" };
    String? type = root.get_string("type");
    if (catch type)
    {
        self.log.error("'%s' has a \"type\" that is not a text, so the app does not use it.", sidecar);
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
        if (entry.value.path == path) return entry.key;
    };
    return 0;
}

<*
 Gives each file that failed a new version, so that its next user loads it again. All of them, because a file can have
 failed for a different one that it needs.

 @param [&inout] self
*>
fn void Registry.retry_failed(&self)
{
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.has_failed()) entry.value.version = ++self.versions;
    };
}

<*
 Says if the version that the file has now did not load. A file that is broken thus gives one line in the log, and not
 one for each entity that uses it.

 @param [&in] self
*>
fn bool File.has_failed(&self) => self.failed_version == self.version;

<*
 Says if a load of the file can work: it is there, it has the type of its users, and it did not fail.

 @param [&in] self
*>
fn bool File.can_load(&self)
{
    return self.path.len && !self.has_failed() && (!self.users || self.has_type(self.loaded_as));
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
        if (loader.name == file.loaded_as && loader.can_read(file.path))
        {
            return loader;
        }
    }
    return null;
}

<*
 Says if a handle of the type `name` can use the file. The sidecar has no module, so two types can have the type of the
 file, and a pointer of the wrong one reads memory that is not its own. The first user thus sets the type.

 @param [&in] self
 @param name : "with its module"
*>
fn bool File.is_of_type(&self, String name)
{
    return self.users ? self.loaded_as == name : self.has_type(name);
}

<*
 Says if the sidecar lets the file be of the type `name`: it has no type, or the last part of `name`. Each type of C3 is
 in a module, so its full name has a dot.

 @param [&in] self
*>
fn bool File.has_type(&self, String name)
{
    return !self.type.len || self.type == name[(name.rindex_of_char('.') ?? -1) + 1..];
}

<*
 Gives the type of the file for the log: from its sidecar, its users or a loader that reads its extension.

 @param [&in] self
 @param [&in] file
 @return "empty if nothing says it"
*>
fn String Registry.type_name_of(&self, assets::File* file)
{
    if (file.type.len) return file.type;
    if (file.users) return file.loaded_as;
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
 Gives the id of a sidecar. A negative number, a number with a fraction and a text are no id.

 @param [&inout] root
 @return? NOT_FOUND
*>
fn ulong? try_get_id(Object* root)
{
    Object* id = root.get("id")!;
    if (!id.is_int() || id.i < 0) return NOT_FOUND~;
    return (ulong)id.i;
}
