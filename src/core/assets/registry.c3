<* The assets of an app: the files that have a sidecar, their loaders, and the assets that are in use. *>
module magic::assets;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

<* There is no such asset, it is not in use, or it did not load. The log says why a load failed. *>
excuse NOT_LOADED;

<* What the name of a sidecar has after the name of its asset file. *>
const String SIDECAR_EXT = ".meta";

<* A file with a sidecar, and its asset while that is loaded. *>
struct File @private
{
    String path; // Owned.
    String type; // Owned.
    String cname; // The type of the handles of its users, with its module. Empty while it has no user. Owned.
    void* asset; // Null while it is not loaded, which can be true of a file that has users. Owned.
    usz users;
    bool is_loading;
    bool has_failed; // The last load failed, and no loader changed since then.
}

<*
 The assets of an app. A file is an asset when it has a sidecar, such as `Brass.mat.meta` for `Brass.mat`:

     { "id": 300085, "type": "Material" }

 An id is a number from 1 to 9223372036854775807, the largest one that the JSON parser reads.

 `load` adds a user and `release` removes one. The last release frees the asset:

     Material* material = app.assets.load(brass)!;
     defer app.assets.release(brass);

 A pointer to an asset is valid until the end of the frame, because a gem that reloads can change the loader of the
 type. Keep the handle, and ask `get` for the pointer in each frame.
*>
struct Registry
{
    Allocator allocator; // Gives the memory of each asset.
    platform::Files* files; // Not owned.
    debug::Log* log; // Not owned.
    HashMap{ulong, assets::File} by_id;
    List{assets::Loader} loaders; // The last loader of a type is the one in use.
    uint loads; // The number of loads that run now. An asset can load the assets that it needs.
    uint frees; // The number of frees that run now.
}

<*
 Finds each asset below `folder`, and loads none.

 @param [&inout] self
 @param [&inout] files : "must stay in memory until the registry is free"
 @param [&inout] log : "must stay in memory until the registry is free"
 @param folder : "empty for an app with no assets"
*>
fn void Registry.init(&self, Allocator allocator, platform::Files* files, debug::Log* log, String folder)
{
    *self = { .allocator = allocator, .files = files, .log = log };
    self.by_id.init(allocator);
    self.loaders.init(allocator, 0);

    if (!folder.len || !files.has_dir(folder)) return;
    @pool()
    {
        foreach (name : files.read_dir(tmem, folder, SIDECAR_EXT, recursive: true))
        {
            if (name.ends_with(SIDECAR_EXT)) add_file(self, string::tformat("%s/%s", folder, name));
        }
    };
    log.debug("Found %d assets in '%s'.", self.by_id.len(), folder);
}

<*
 Frees each asset, also one that has users.

 @param [&inout] self
*>
fn void Registry.free(&self)
{
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.asset) free_asset(self, &entry.value);
    };
    // Not in the loop before, because an asset can release an asset that comes earlier.
    self.by_id.@each_entry(; entry)
    {
        entry.value.path.free(self.allocator);
        entry.value.type.free(self.allocator);
        entry.value.cname.free(self.allocator);
    };
    self.by_id.free();
    self.loaders.free();
}

<*
 Makes `loader` the loader of its type, in place of the one that the type has. The assets of the type that are in use
 load again with it at the next `get`. A gem calls `Gem.register_asset_loader`.

 @param [&inout] self
 @return "false if a different type with the same name has a loader, or if a loader calls this"
 @require loader.load != null
*>
fn bool Registry.register(&self, assets::Loader loader)
{
    // The asset that loads now would get the free function of the new loader.
    if (self.loads || self.frees)
    {
        self.log.error("The loader of '%s' is not registered during a load or a free.", loader.cname);
        return false;
    }
    assets::Loader*? current = find_loader(self, loader.type);
    if (try current && current.cname != loader.cname)
    {
        self.log.error(
            "The loader of '%s' is not registered: '%s' has the asset type name '%s'.",
            loader.cname,
            current.cname,
            loader.type
        );
        return false;
    }
    unload_type(self, loader.type);
    self.loaders.push(loader);
    return true;
}

<*
 Removes `loader`, and frees the assets that it loaded. The type gets back the loader that it had before.

 @param [&inout] self
 @require !self.loads && !self.frees : "a loader must not remove a loader"
*>
fn void Registry.unregister(&self, assets::Loader loader)
{
    foreach_r (i, &registered : self.loaders)
    {
        if (registered.type != loader.type || registered.load != loader.load) continue;
        assets::Loader*? current = find_loader(self, loader.type);
        if (try current && current == registered) unload_type(self, loader.type);
        self.loaders.remove_at(i);
        return;
    }
}

<*
 Adds a user to the asset, and loads it if it is not loaded. Call `release` one time for each load.

 @param [&inout] self
 @return "not owned, valid until the end of the frame or the last release"
 @return? NOT_LOADED
*>
macro Registry.load(&self, handle)
{
    return handle.typed(load_asset(self, handle.id, handle.type_name(), handle.type_cname()))!;
}

<*
 Gives an asset that has a user, and adds no user.

 @param [&inout] self
 @return "not owned, valid until the end of the frame or the last release"
 @return? NOT_LOADED
*>
macro Registry.get(&self, handle)
{
    return handle.typed(get_asset(self, handle.id, handle.type_name(), handle.type_cname()))!;
}

<*
 Removes a user from the asset, and frees it if that was the last one.

 @param [&inout] self
*>
macro void Registry.release(&self, handle)
{
    release_asset(self, handle.id, handle.type_name(), handle.type_cname());
}

module magic::assets @private;
import std::collections::list, std::collections::map, std::collections::object, std::encoding::json, magic;

<*
 Adds the asset file of one sidecar, or logs why it is not an asset.

 @param [&inout] self
*>
fn void add_file(assets::Registry* self, String sidecar) => @pool()
{
    String? text = self.files.try_read_text(tmem, sidecar);
    if (catch text)
    {
        self.log.error("'%s' did not read, so its file is not an asset.", sidecar);
        return;
    }
    Object*? root = json::tparse(text);
    if (catch err = root)
    {
        self.log.error("'%s' is not JSON, so its file is not an asset: %s.", sidecar, err);
        return;
    }
    ulong id = root.is_map() ? (get_id(root) ?? 0) : 0;
    String type = root.is_map() ? (root.get_string("type") ?? "") : "";
    if (!id || !type.len)
    {
        self.log.error("'%s' must have an \"id\" of 1 or more and a \"type\", so its file is not an asset.", sidecar);
        return;
    }
    String path = sidecar[:sidecar.len - SIDECAR_EXT.len];
    if (!self.files.has_file(path))
    {
        self.log.error("'%s' has no asset file beside it.", sidecar);
        return;
    }
    if (try other = self.by_id.get_ref(id))
    {
        self.log.error("'%s' is not an asset: '%s' has the id %d too.", path, other.path, id);
        return;
    }
    self.by_id.set(id, { .path = path.copy(self.allocator), .type = type.copy(self.allocator) });
}

<*
 Gives the id of a sidecar. A negative number, a number with a fraction and a text are no id.

 @param [&inout] root
 @return? NOT_FOUND
*>
fn ulong? get_id(Object* root)
{
    Object* id = root.get("id")!;
    if (!id.is_int() || id.i < 0) return NOT_FOUND~;
    return (ulong)id.i;
}

<*
 @param [&in] self
 @return? NOT_FOUND
*>
fn assets::Loader*? find_loader(assets::Registry* self, String type)
{
    foreach_r (&loader : self.loaders) if (loader.type == type) return loader;
    return NOT_FOUND~;
}

<*
 Says if a handle of the type `cname` can use `file`. The name alone is not enough, because two modules can have a type
 with one name, and a pointer of the wrong type reads memory that is not its own.

 @param [&in] file
 @param cname : "the name of the type of the handle, with its module"
*>
fn bool is_of_type(assets::File* file, String type, String cname)
{
    return file.type == type && (!file.users || file.cname == cname);
}

<*
 @param [&inout] self
 @param cname : "the name of the type of the handle, with its module"
 @return? NOT_LOADED
*>
fn void*? load_asset(assets::Registry* self, ulong id, String type, String cname)
{
    if (!id) return NOT_LOADED~; // An empty slot is not a mistake, so it gets no line in the log.
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file)
    {
        self.log.error("No asset has the id %d.", id);
        return NOT_LOADED~;
    }
    if (!is_of_type(file, type, cname))
    {
        self.log.error("'%s' did not load: it is a '%s', and the handle is of a '%s'.", file.path, file.type, cname);
        return NOT_LOADED~;
    }
    // The first user sets the type. A copy, because the text can be in the library of a gem.
    bool is_first = !file.users && !file.is_loading;
    if (is_first) file.cname = cname.copy(self.allocator);
    defer catch if (is_first) forget_cname(self, file);
    if (!file.asset) load_file(self, file)!;
    file.users++;
    return file.asset;
}

<*
 @param [&inout] self
 @param cname : "the name of the type of the handle, with its module"
 @return? NOT_LOADED
*>
fn void*? get_asset(assets::Registry* self, ulong id, String type, String cname)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return NOT_LOADED~;
    if (!file.users || !is_of_type(file, type, cname)) return NOT_LOADED~;
    if (!file.asset)
    {
        // A caller can ask in each frame, and the log needs the cause one time.
        if (file.has_failed) return NOT_LOADED~;
        load_file(self, file)!;
    }
    return file.asset;
}

<*
 @param [&inout] self
 @param cname : "the name of the type of the handle, with its module"
*>
fn void release_asset(assets::Registry* self, ulong id, String type, String cname)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return;
    if (!is_of_type(file, type, cname))
    {
        self.log.error("'%s' keeps its user: it is a '%s', and the handle is of a '%s'.", file.path, file.type, cname);
        return;
    }
    if (!file.users)
    {
        self.log.error("'%s' was released more times than it was loaded.", file.path);
        return;
    }
    file.users--;
    if (file.users) return;
    if (file.asset) free_asset(self, file);
    forget_cname(self, file);
}

<*
 @param [&in] self
 @param [&inout] file
*>
fn void forget_cname(assets::Registry* self, assets::File* file)
{
    file.cname.free(self.allocator);
    file.cname = {};
}

<*
 Loads the asset of `file`, or logs why it did not load.

 @param [&inout] self
 @param [&inout] file
 @return? NOT_LOADED
*>
fn void? load_file(assets::Registry* self, assets::File* file) => @pool()
{
    if (self.frees)
    {
        // The loader of the file can be on its way out, and then nothing frees what it loads now.
        self.log.error("'%s' did not load: a loader frees an asset now.", file.path);
        return NOT_LOADED~;
    }
    if (file.is_loading)
    {
        self.log.error("'%s' did not load: it needs itself.", file.path);
        return NOT_LOADED~;
    }
    file.is_loading = true;
    file.has_failed = true;
    self.loads++;
    defer
    {
        file.is_loading = false;
        self.loads--;
    }

    assets::Loader*? loader = find_loader(self, file.type);
    if (catch loader)
    {
        self.log.error("'%s' did not load: the type '%s' has no loader.", file.path, file.type);
        return NOT_LOADED~;
    }
    if (loader.cname != file.cname)
    {
        self.log.error("'%s' did not load: its loader makes a '%s', not a '%s'.", file.path, loader.cname, file.cname);
        return NOT_LOADED~;
    }
    if (!loader.can_read(file.path))
    {
        self.log.error("'%s' did not load: the loader of '%s' does not read its extension.", file.path, file.type);
        return NOT_LOADED~;
    }
    String? settings = self.files.try_read_text(tmem, string::tformat("%s%s", file.path, SIDECAR_EXT));
    String? data = self.files.try_read_text(tmem, file.path);
    if (catch settings, data)
    {
        self.log.error("'%s' did not load: the file or its sidecar did not read.", file.path);
        return NOT_LOADED~;
    }

    void* asset = alloc::calloc(self.allocator, loader.size);
    assets::Source source = { .registry = self, .path = file.path, .settings = settings, .data = (char[])data };
    if (catch err = loader.load(&source, asset))
    {
        alloc::free(self.allocator, asset);
        self.log.error("'%s' did not load: %s.", file.path, err);
        return NOT_LOADED~;
    }
    file.asset = asset;
    file.has_failed = false;
}

<*
 Frees the asset of `file`, which keeps its users.

 @param [&inout] self
 @param [&inout] file
 @require file.asset != null
*>
fn void free_asset(assets::Registry* self, assets::File* file)
{
    void* asset = file.asset;
    file.asset = null;
    self.frees++;
    defer self.frees--;
    // Its loader is there: `unregister` frees the assets of a loader before it removes the loader.
    if (try loader = find_loader(self, file.type) && loader.free) loader.free(self, asset);
    alloc::free(self.allocator, asset);
}

<*
 Frees each asset of one type before the type gets a different loader. The users stay. Each asset that failed can load
 again, because one of a different type can need an asset of this type.

 @param [&inout] self
*>
fn void unload_type(assets::Registry* self, String type)
{
    self.by_id.@each_entry(; entry)
    {
        entry.value.has_failed = false;
        if (entry.value.type == type && entry.value.asset) free_asset(self, &entry.value);
    };
}
