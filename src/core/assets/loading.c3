<* Loads, gives and unloads the assets that the handles name. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* There is no such asset, it is not in use, or it did not load. The log says why a load failed. *>
excuse NOT_LOADED;

// --- Public API ---

<*
 Adds a user to the asset, and loads it if it is not loaded. Call `unload` one time for each load. A file that failed
 is not read again before a call of `try_reload` or a change of the loaders.

     Material* material = assets::try_load(&app.assets, brass)!;
     defer assets::unload(&app.assets, brass);

 A pointer to an asset is valid until the end of the frame, because a gem that reloads can change the loader of the
 type. Keep the handle, and ask `try_get` for the pointer in each frame.

 @param [&inout] registry
 @return "not owned, valid until the end of the frame, the last unload or a reload"
 @return? NOT_LOADED
*>
macro try_load(assets::Registry* registry, handle)
{
    return handle.typed(registry.try_add_user(handle.id, handle.type_name()))!;
}

<*
 Gives an asset that has a user, and adds no user.

 @param [&inout] registry
 @return "not owned, valid until the end of the frame, the last unload or a reload"
 @return? NOT_LOADED
*>
macro try_get(assets::Registry* registry, handle)
{
    return handle.typed(registry.try_use(handle.id, handle.type_name()))!;
}

<*
 Gives a number that is new after each load of an asset that has a user. A renderer keeps it beside what it made from
 the asset, and so finds that the asset is no longer the same one.

 @param [&inout] registry
 @return? NOT_LOADED
*>
macro ulong? try_version(assets::Registry* registry, handle)
{
    registry.try_use(handle.id, handle.type_name())!;
    return registry.version_of(handle.id);
}

<*
 Loads an asset that has a user again from its file. If the file does not load, the asset stays as it is. The new file
 must not need an asset that needs this one, because the two then keep each other loaded until the app closes. Each
 asset that failed before, also one with no user, can then load again.

 @param [&inout] registry
 @return? NOT_LOADED
*>
macro void? try_reload(assets::Registry* registry, handle)
{
    return registry.try_replace(handle.id, handle.type_name());
}

<*
 Removes a user from the asset, and frees it if that was the last one.

 @param [&inout] registry
*>
macro void unload(assets::Registry* registry, handle) => registry.remove_user(handle.id, handle.type_name());

// --- Private API ---

module magic::assets @private;
import magic;

<*
 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
 @return? NOT_LOADED
*>
fn void*? Registry.try_add_user(&self, ulong id, String name)
{
    assets::File* file = self.try_find_file(id, name)!;
    // A file that loads now can have failed before, and then the log must say that it needs itself.
    if (!file.asset && !file.is_loading && !file.can_load()) return NOT_LOADED~;

    // The first user sets the type. A copy, because the text can be in the library of a gem.
    bool is_first = !file.users && !file.is_loading;
    if (is_first) file.loaded_as = name.copy(self.allocator);
    defer catch if (is_first) self.forget_type(file);

    // An asset that reloads is there, but it must not become its own user: that user would never leave.
    if (!file.asset || file.is_loading) self.try_load_file(file)!;
    file.users++;
    return file.asset;
}

<*
 Adds a user to the asset, also if it does not load. `try_use` gives the asset after a person made its file right.

 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
 @return? NOT_LOADED : "there is no such asset, or it needs itself; it then has no new user"
*>
fn void? Registry.try_link(&self, ulong id, String name)
{
    assets::File* file = self.try_find_file(id, name)!;
    // Its new user would be the asset itself, and would never leave. The load says so in the log.
    if (file.is_loading) return self.try_load_file(file);

    if (!file.users) file.loaded_as = name.copy(self.allocator);
    // The log says why it did not load.
    if (!file.asset && file.can_load()) (void)self.try_load_file(file);
    file.users++;
}

<*
 Gives the file for a handle of the type `name`, or logs why there is none.

 @param [&inout] self
 @param name : "with its module"
 @return? NOT_LOADED
*>
fn assets::File*? Registry.try_find_file(&self, ulong id, String name)
{
    if (!id) return NOT_LOADED~; // An empty slot is not a mistake, so it gets no line in the log.
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file)
    {
        self.log.error("No asset has the id %d.", id);
        return NOT_LOADED~;
    }
    // Before the load, because a load that fails stops the next user, who can have the right handle.
    // A file that is gone has no extension, and its type is known when it comes back.
    bool is_wrong = file.path.len && !file.type.len && !file.users && self.is_for_others(file, name);
    if (is_wrong || !file.is_of_type(name))
    {
        String type = self.type_name_of(file);
        self.log.error("'%s' did not load: it is a '%s', and the handle is of a '%s'.", file.path, type, name);
        return NOT_LOADED~;
    }
    return file;
}

<*
 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
 @return? NOT_LOADED
*>
fn void*? Registry.try_use(&self, ulong id, String name)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return NOT_LOADED~;
    if (!file.users || !file.is_of_type(name)) return NOT_LOADED~;
    if (!file.asset)
    {
        // A caller can ask in each frame, and the log needs the cause one time.
        if (file.is_loading || !file.can_load()) return NOT_LOADED~;
        self.try_load_file(file)!;
    }
    return file.asset;
}

<*
 @param [&in] self
 @return "the asset type of the handles of the users of `id`, with its module"
*>
fn String Registry.type_of(&self, ulong id)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return "";
    return file.loaded_as;
}

<* @param [&in] self *>
fn ulong Registry.version_of(&self, ulong id)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return 0;
    return file.version;
}

<*
 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
 @return? NOT_LOADED
*>
fn void? Registry.try_replace(&self, ulong id, String name)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return NOT_LOADED~;
    self.retry_failed();
    if (!file.users || !file.is_of_type(name) || !file.can_load()) return NOT_LOADED~;
    return self.try_load_again(file);
}

<*
 Puts a new asset in the place of the old one, which stays if the file does not load.

 @param [&inout] self
 @param [&inout] file : "with users"
 @return? NOT_LOADED
*>
fn void? Registry.try_load_again(&self, assets::File* file)
{
    void* old = file.asset;
    self.try_load_file(file)!;
    // After the load, so that an asset that both need stays loaded.
    if (old) self.free_asset(file, old);
}

<*
 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
*>
fn void Registry.remove_user(&self, ulong id, String name)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return;
    if (!file.is_of_type(name))
    {
        String type = self.type_name_of(file);
        self.log.error("'%s' keeps its user: it is a '%s', and the handle is of a '%s'.", file.path, type, name);
        return;
    }
    if (!file.users)
    {
        self.log.error("'%s' was unloaded more times than it was loaded.", file.path);
        return;
    }

    file.users--;
    if (file.users) return;
    self.drop_asset(file);
    self.forget_type(file);
}

<*
 Makes a new asset from `file` and puts it there, or logs why it did not load. Does not free the asset that is there.

 @param [&inout] self
 @param [&inout] file
 @return? NOT_LOADED
*>
fn void? Registry.try_load_file(&self, assets::File* file) => @pool()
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
    // Not for a reload that failed: the old asset is there, and its version must stay the same.
    defer catch if (!file.asset)
    {
        file.failed_version = file.version;
        file.is_lost = true;
    }
    self.loads++;
    defer
    {
        file.is_loading = false;
        self.loads--;
    }

    assets::Loader* loader = self.loader_of(file);
    if (!loader)
    {
        self.log.error("'%s' did not load: no loader of '%s' reads its extension.", file.path, file.loaded_as);
        return NOT_LOADED~;
    }
    String? meta = self.files.try_read_text(tmem, string::tformat("%s%s", file.path, SIDECAR_EXT));
    String? data = self.files.try_read_text(tmem, file.path);
    if (catch meta, data)
    {
        self.log.error("'%s' did not load: the file or its sidecar did not read.", file.path);
        return NOT_LOADED~;
    }

    void* asset = alloc::calloc(self.allocator, loader.size);
    if (loader.defaults) mem::copy(asset, loader.defaults, loader.size);
    assets::Source source = { .registry = self, .path = file.path, .meta = meta, .data = (char[])data };
    if (catch err = loader.load(&source, asset))
    {
        alloc::free(self.allocator, asset);
        self.log.error("'%s' did not load: %s.", file.path, err);
        return NOT_LOADED~;
    }

    file.asset = asset;
    file.is_lost = false;
    file.version = ++self.versions;
}

<*
 Frees the asset of `file` if it is loaded. The file keeps its users.

 @param [&inout] self
 @param [&inout] file
*>
fn void Registry.drop_asset(&self, assets::File* file)
{
    if (!file.asset) return;
    void* asset = file.asset;
    file.asset = null;
    self.free_asset(file, asset);
}

<*
 Frees `asset`, which the loader of `file` made.

 @param [&inout] self
 @param [&in] file
 @param [&inout] asset
*>
fn void Registry.free_asset(&self, assets::File* file, void* asset)
{
    self.frees++;
    defer self.frees--;
    // Its loader is there: the registry drops the assets of a loader before a different one takes its place.
    assets::Loader* loader = self.loader_of(file);
    if (loader && loader.free) loader.free(self, asset);
    alloc::free(self.allocator, asset);
}

<*
 @param [&in] self
 @param [&inout] file
*>
fn void Registry.forget_type(&self, assets::File* file)
{
    file.loaded_as.free(self.allocator);
    file.loaded_as = {};
}
