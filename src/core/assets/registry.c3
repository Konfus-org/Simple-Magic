<* The assets of an app: the files that have a sidecar, and the loaders of each asset type. *>
module magic::assets;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

// --- Constants and faults ---

<* What the name of a sidecar has after the name of its asset file. *>
const String SIDECAR_EXT = ".meta";

// --- Types ---

<*
 The assets of an app. A file is an asset when it has a sidecar, such as `Brass.material.meta` for `Brass.material`:

     { "id": 300085, "type": "Material" }

 An id is a number from 1 to 9223372036854775807, the largest one that the JSON parser reads. To use an asset, call
 `assets::try_load`, `assets::try_get` and `assets::unload`.
*>
struct Registry
{
    Allocator allocator; // Gives the memory of each asset.
    platform::FileSystem* files; // Not owned.
    debug::Log* log; // Not owned.
    HashMap{ulong, assets::File} by_id;
    List{assets::Loader} loaders; // The last one that can read a file loads it.
    ulong versions; // The last version that a file got.
    uint loads; // The number of loads that run now. An asset can load the assets that it needs.
    uint frees; // The number of frees that run now.
}

<* A file with a sidecar, and its asset while that is loaded. *>
struct File @private
{
    String path; // Owned.
    String type; // The type in the sidecar, which has no module. Owned.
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
*>
fn void Registry.init(&self, Allocator allocator, platform::FileSystem* files, debug::Log* log, String folder)
{
    *self = { .allocator = allocator, .files = files, .log = log };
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
 Loads the asset of a changed file again, or adds a new asset. `path` can also be a sidecar. The app calls it for each
 file of its asset folder.

 @param [&inout] self
*>
fn void Registry.on_file_changed(&self, String path) => @pool()
{
    bool is_sidecar = path.ends_with(SIDECAR_EXT);
    String asset_path = is_sidecar ? path[:path.len - SIDECAR_EXT.len] : path;
    String sidecar = is_sidecar ? path : string::tformat("%s%s", path, SIDECAR_EXT);

    ulong id = self.id_of(asset_path);
    if (!id)
    {
        // Without a log line, because the other one of the two files can come later.
        if (!self.files.has_file(asset_path) || !self.files.has_file(sidecar)) return;
        sz known = self.by_id.len();
        self.add_file(sidecar);
        if (self.by_id.len() == known) return;
        self.log.info("Found the asset '%s'.", asset_path);
        self.retry_failed(); // One of them can need the new asset.
        return;
    }

    assets::File* file = self.by_id.get_ref(id)!!;
    if (is_sidecar)
    {
        Sidecar? now = self.try_read_sidecar(sidecar);
        if (catch now) return;
        if (now.id != id || now.type != file.type)
        {
            self.log.error("'%s' has a new id or type, which the app reads only at its start.", sidecar);
            return;
        }
    }
    if (!file.users)
    {
        self.retry_failed();
        return;
    }
    self.log.info("Asset file '%s' changed.", path);
    (void)self.try_replace(id, file.loaded_as); // The log says why it did not load.
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

<* What the engine reads from a sidecar. A loader can read more. *>
struct Sidecar
{
    ulong id;
    String type; // Not owned.
}

<*
 Adds the asset file of one sidecar, or logs why it is not an asset.

 @param [&inout] self
*>
fn void Registry.add_file(&self, String sidecar) => @pool()
{
    Sidecar? found = self.try_read_sidecar(sidecar);
    if (catch found) return;

    String path = sidecar[:sidecar.len - SIDECAR_EXT.len];
    if (!self.files.has_file(path))
    {
        self.log.error("'%s' has no asset file beside it.", sidecar);
        return;
    }
    if (try other = self.by_id.get_ref(found.id))
    {
        self.log.error("'%s' is not an asset: '%s' has the id %d too.", path, other.path, found.id);
        return;
    }

    self.by_id.set(
        found.id,
        { .path = path.copy(self.allocator), .type = found.type.copy(self.allocator), .version = ++self.versions }
    );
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
    String type = root.is_map() ? (root.get_string("type") ?? "") : "";
    if (!id || !type.len)
    {
        self.log.error("'%s' must have an \"id\" of 1 or more and a \"type\", so the app does not use it.", sidecar);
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
    if (self.users) return self.loaded_as == name;
    // Each type of C3 is in a module, so its full name has a dot.
    return self.type == name[(name.rindex_of_char('.') ?? -1) + 1..];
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
