<* Loads, gives and unloads the assets that the handles name. *>
module magic::assets;
import std::collections::list, magic;

// --- Constants and faults ---

<* There is no such asset, it is not in use, or it did not load. The log says why a load failed. *>
excuse NOT_LOADED;

// --- Public API ---

<*
 Adds a user to the asset, and loads it if it is not loaded. Call `unload` one time for each load. A file that failed
 is not read again before a call of `try_reload`, or a change of a file or of the serializers.

     Material* material = assets::try_load(&app.assets, brass)!;
     defer assets::unload(&app.assets, brass);

 A pointer to an asset is valid until the end of the frame, because a gem that reloads can change the serializer of the
 type. Keep the handle, and ask `try_get` for the pointer in each frame.

 @param [&inout] registry
 @return "not owned, valid until the end of the frame, the last unload or a reload"
 @return? NOT_LOADED
*>
macro try_load(assets::Registry* registry, handle)
{
    return cast_asset(handle, registry.try_load(handle.id, handle.asset_type()))!;
}

<*
 Gives an asset that has a user, and adds no user.

 @param [&inout] registry
 @return "not owned, valid until the end of the frame, the last unload or a reload"
 @return? NOT_LOADED
*>
macro try_get(assets::Registry* registry, handle)
{
    return cast_asset(handle, registry.try_get(handle.id, handle.asset_type()))!;
}

<*
 Says if the registry has an asset for the handle, also one whose file is broken, and for a handle that failed before.
 It writes nothing to the log.

 @param [&in] registry
*>
macro bool is_asset(assets::Registry* registry, handle)
{
    return registry.is_asset(handle.asset_id(), handle.asset_type());
}

<*
 Gives a number that is new after each load of an asset that has a user. A renderer keeps it beside what it made from
 the asset, and so finds that the asset is no longer the same one.

 @param [&inout] registry
 @return? NOT_LOADED
*>
macro ulong? try_version(assets::Registry* registry, handle)
{
    registry.try_get(handle.id, handle.asset_type())!;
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
    return registry.try_reload(handle.id, handle.asset_type());
}

<*
 Loads each asset that `value` has a handle to, such as the model and the materials of a `Renderer`, but not one of a
 handle that is `@Lazy`. An asset that does not load is there after a person made its file right. A handle fails, such
 as the `icon` of a `Spell` with `"icon": 12`, and then names no asset before the next `load`, if:

 - No asset has the id 12.
 - The asset 12 is a model, and `icon` is a `Handle{Texture}`.
 - The asset 12 loads now, because it needs this spell.

 Two assets must not need each other. If the second one loads after a file changed, the two keep each other loaded until
 the app closes.

     assets::load(&app.assets, &renderer);

 @param [&inout] registry
 @param [&inout] value : "a struct or an array"
 @param [inout] loaded : "gets the id of each asset, for an `unload` with no `value`; null if the handles stay there"
 @return "the number of handles that failed; the log says why"
*>
macro uint load(assets::Registry* registry, value, List{ulong}* loaded = null)
{
    $assert !$defined((*value).array_view()) : "Give a struct or an array, and not a list.";
    HandleUser user = { .registry = registry, .loaded = loaded };
    assets::visit_handles{$Typeof(*value)}(value, &assets::load_handle, &user);
    return user.failures;
}

<*
 Removes a user from an asset, and frees the asset if that was the last one. Give it the handles that the load got: a
 gem can change a handle in a component, such as the gem `lod` does with the model of an entity.

     assets::unload(&app.assets, brass); // One handle, after `try_load`.
     assets::unload(&app.assets, &renderer); // Each handle in a value, after `load`.
     assets::unload(&app.assets, ids); // The `ulong[]` that `load` gave.

 @param [&inout] registry
*>
macro void unload(assets::Registry* registry, value)
{
    $switch:
        $case $Typeof(value) == ulong[]:
            foreach (id : value) registry.unload(id, registry.type_of(id));
        $case $Typeof(value)::kind == POINTER:
            $assert !$defined((*value).array_view()) : "Give the `array_view()` of a list of ids.";
            HandleUser user = { .registry = registry };
            assets::visit_handles{$Typeof(*value)}(value, &assets::unload_handle, &user);
        $default:
            registry.unload(value.id, value.asset_type());
    $endswitch
}

// --- Private API ---

module magic::assets @private;
import magic;

<*
 Gives `asset` the type that `handle` names.

 @param [in] asset
*>
macro cast_asset(handle, void* asset)
{
    var $Asset = $Typefrom($Typeof(handle)::generic_args[0]); // `Texture` for a `Handle{Texture}`.
    return ($Asset*)asset;
}

<*
 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
 @return? NOT_LOADED
*>
fn void*? Registry.try_load(&self, ulong id, String name)
{
    assets::File* file = self.try_find_file(id, name)!;
    // A file that loads now can have failed before, and then the log must say that it needs itself.
    bool needs_itself = file.state == LOADING || file.state == BAKING;
    if (!file.asset && !needs_itself && !file.can_load()) return NOT_LOADED~;

    // The first user sets the type. A copy, because the text can be in the library of a gem.
    bool is_first = !file.users && !needs_itself;
    if (is_first) file.asset_type = name.copy(self.allocator);
    defer catch if (is_first) self.forget_type(file);

    // An asset that reloads is there, but it must not become its own user: that user would never leave.
    if (!file.asset || needs_itself) self.try_load_file(file)!;
    file.users++;
    return file.asset;
}

<*
 Adds a user to the asset that an asset or an entity needs, also if it does not load. `try_get` gives it after a person
 made its file right.

 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
 @return? NOT_LOADED : "there is no such asset, or it needs itself; it then has no new user"
*>
fn void? Registry.try_add_dependency(&self, ulong id, String name)
{
    assets::File* file = self.try_find_file(id, name)!;
    // Its new user would be the asset itself, and would never leave. The load says so in the log.
    if (file.state == LOADING || file.state == BAKING) return self.try_load_file(file);

    if (!file.users) file.asset_type = name.copy(self.allocator);
    // The log says why it did not load.
    if (!file.asset && file.can_load()) (void)self.try_load_file(file);
    file.users++;
}

<*
 @param [&in] self
 @param name : "of the asset type of the handle, with its module"
*>
fn bool Registry.is_asset(&self, ulong id, String name)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return false;
    if (!file.can_be(name)) return false;
    // A file that is gone has no extension, and its type is known when it comes back.
    return file.state == MISSING || file.users || !self.is_for_others(file, name);
}

<*
 Gives the file for a handle of the type `name`, or logs why there is none.

 @param [&inout] self
 @param name : "with its module"
 @return? NOT_LOADED
*>
fn assets::File*? Registry.try_find_file(&self, ulong id, String name) => @pool()
{
    // An empty slot is not a mistake, and the log has the line of a handle that failed.
    if (!id || id & FAILED_BIT) return NOT_LOADED~;
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file)
    {
        self.log.error("No asset has the id %d.", id);
        return NOT_LOADED~;
    }
    // Before the load, because a load that fails stops the next user, who can have the right handle.
    if (!self.is_asset(id, name))
    {
        String type = self.type_name_of(file);
        self.log.error("'%s' did not load: it is a '%s', and the handle is of a '%s'.", file.label(id), type, name);
        return NOT_LOADED~;
    }
    return file;
}

<*
 @param [&inout] self
 @param name : "of the asset type of the handle, with its module"
 @return? NOT_LOADED
*>
fn void*? Registry.try_get(&self, ulong id, String name)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return NOT_LOADED~;
    if (!file.users || !file.can_be(name)) return NOT_LOADED~;
    if (!file.asset)
    {
        // A caller can ask in each frame, and the log needs the cause one time.
        if (!file.can_load()) return NOT_LOADED~;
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
    return file.asset_type;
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
fn void? Registry.try_reload(&self, ulong id, String name) => @pool()
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return NOT_LOADED~;
    self.retry_failed();
    if (!file.users || !file.can_be(name) || !file.can_load()) return NOT_LOADED~;
    self.try_load_again(file)!;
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
fn void Registry.unload(&self, ulong id, String name) => @pool()
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return;
    if (!file.users)
    {
        self.log.error("'%s' was unloaded more times than it was loaded.", file.label(id));
        return;
    }
    if (!file.can_be(name))
    {
        String type = self.type_name_of(file);
        self.log.error("'%s' keeps its user: it is a '%s', and the handle is of a '%s'.", file.label(id), type, name);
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
    if (self.has_state(UNLOADING))
    {
        // The serializer of the file can be on its way out, and then nothing frees what it loads now.
        self.log.error("'%s' did not load: a serializer frees an asset now.", file.path);
        return NOT_LOADED~;
    }
    if (file.state == LOADING || file.state == BAKING)
    {
        self.log.error("'%s' did not load: it needs itself.", file.path);
        return NOT_LOADED~;
    }

    file.state = LOADING;
    defer
    {
        // A reload that failed keeps the old asset.
        file.state = file.asset ? LOADED : FAILED;
    }

    String? path = bake(self, file.path);
    if (catch path) return NOT_LOADED~; // The log says why.
    assets::Serializer* serializer = self.serializer_of(file);
    if (!serializer)
    {
        self.log.error("'%s' did not load: no serializer of '%s' reads its extension.", file.path, file.asset_type);
        return NOT_LOADED~;
    }
    String? meta = self.files.try_read_text(tmem, string::tformat("%s%s", path, META_EXT));
    String? data = self.files.try_read_text(tmem, path);
    if (catch meta, data)
    {
        self.log.error("'%s' did not load: the file or its meta file did not read.", file.path);
        return NOT_LOADED~;
    }

    void* asset = self.new_asset(serializer);
    assets::Source source = {
        .registry = self, .id = self.id_of(file.path), .path = path, .meta = meta, .data = (char[])data
    };
    if (catch err = serializer.load(&source, asset))
    {
        alloc::free(self.allocator, asset);
        self.log.error("'%s' did not load: %s.", file.path, err);
        return NOT_LOADED~;
    }

    file.asset = asset;
    file.version++;
    file.free_traits(self.allocator); // They can be from before the last save.
}

<*
 @param [&inout] self
 @param [&in] serializer
 @return "with the defaults of the serializer, from the allocator of the registry"
*>
fn void* Registry.new_asset(&self, assets::Serializer* serializer)
{
    void* asset = alloc::calloc(self.allocator, serializer.size);
    if (serializer.defaults) mem::copy(asset, serializer.defaults, serializer.size);
    return asset;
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
    if (file.state == LOADED) file.state = UNLOADED;
    self.free_asset(file, asset);
}

<*
 Frees `asset`, which the serializer of `file` made.

 @param [&inout] self
 @param [&inout] file
 @param [&inout] asset
*>
fn void Registry.free_asset(&self, assets::File* file, void* asset)
{
    assets::FileState before = file.state;
    file.state = UNLOADING;
    defer file.state = before;
    // Its serializer is there: the registry drops the assets of a serializer before a different one takes its place.
    assets::Serializer* serializer = self.serializer_of(file);
    if (serializer && serializer.unload) serializer.unload(self, asset);
    alloc::free(self.allocator, asset);
}

<*
 @param [&in] self
 @param [&inout] file
*>
fn void Registry.forget_type(&self, assets::File* file)
{
    file.asset_type.free(self.allocator);
    file.asset_type = {};
}
