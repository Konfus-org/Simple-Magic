<* The loader of one asset type: how a file becomes an asset. *>
module magic::assets;
import std::collections::object, magic;

// --- Constants and faults ---

const usz MAX_EXTENSIONS = 4;

<* The largest alignment of an asset, which each block of the heap has. *>
const usz MAX_ALIGNMENT = 16;

// --- Types ---

<* What a loader makes an asset from. It is gone when the loader returns, so copy what the asset keeps. *>
struct Source
{
    assets::Registry* registry; // Its `allocator` gives the memory of the asset. Not owned.
    String path; // Not owned.
    // The JSON of the meta file. It is a text, because a gem cannot read an `Object` that the engine parsed: the two
    // have different type ids. Not owned.
    String meta;
    char[] data; // What the file holds, or what the `bake` of the loader made from it. Not owned.
}

<*
 The functions that load and unload the assets of one type from some extensions. Make one with `assets::loader` or
 `assets::json_loader`. A type can have a loader for each of its file formats.
*>
struct Loader
{
    String name; // The name of the asset type, as `Handle.asset_type` gives it. Not owned.
    String[MAX_EXTENSIONS] extensions; // Without the dot. Not owned.
    sz size; // Of the asset type.
    // `void` in place of the type, because the registry keeps the loaders of all types in one list.
    assets::LoadFn{void} load;
    assets::UnloadFn{void} unload; // Null if the assets own nothing.
    assets::BakeFn bake; // Null if `load` reads the file as a person wrote it.
    ulong bake_version; // Give it a new number after a change of `bake`, so that the cache does not count.
    void* defaults; // What a new asset starts as. Null for an asset that is all zero. Not owned.
}

// `Loaded` and not `Asset`, because `LoadFn{void}` would also make each function of `Asset` for `void`.

<*
 Fills in `asset`, which has the defaults of the loader, from the file. It frees what it allocated if it gives a fault.

 @param [&in] source
 @param [&inout] asset
*>
alias LoadFn <Loaded> = fn void?(assets::Source* source, Loaded* asset);

<*
 Frees what the asset owns, and unloads the assets that its `LoadFn` loaded. It must not load an asset. The registry
 frees the asset itself.

 @param [&inout] registry
 @param [&inout] asset
*>
alias UnloadFn <Loaded> = fn void(assets::Registry* registry, Loaded* asset);

// --- Public API ---

<*
 Makes a loader of the type `Asset` for a file format.

     assets::loader{Model}({ "glb", "gltf" }, &try_load_model, &unload_model)

 @param [in] extensions : "of the files that the loader reads, without the dot"
 @param unload : "null if the assets own nothing"
 @param bake : "null if `load` reads the file as a person wrote it"
 @require extensions.len > 0 && extensions.len <= MAX_EXTENSIONS : "a loader has 1 to 4 extensions"
 @require load != null
*>
fn assets::Loader loader(
    String[] extensions,
    assets::LoadFn{Asset} load,
    assets::UnloadFn{Asset} unload = null,
    assets::BakeFn bake = null
) <Asset>
{
    $assert Asset::alignment <= MAX_ALIGNMENT : "The alignment of an asset must be 16 or less.";
    assets::Loader made = {
        .name = Asset::cname,
        .size = Asset::size,
        .load = (assets::LoadFn{void})load,
        .unload = (assets::UnloadFn{void})unload,
        .bake = bake,
    };
    made.extensions[:extensions.len] = extensions[..];
    return made;
}

<*
 Makes the loader of the struct `Asset` for JSON, from the files that have the name of the type as the extension.
 `assets::try_read_json` says how a field gets its value.

     struct Spell { String name; float damage; assets::Handle{assets::Texture} icon; }

     app.assets.register_loader(assets::json_loader{Spell}()); // Reads `fireball.spell`:
     // { "name": "Fireball", "damage": 8, "icon": 12 }

 The spell is a user of its icon until it unloads. It does not load if `assets::load` cannot use a handle, such as an
 `icon` that is the id of a model. If the type has a method `fn void? try_check(&self)`, an asset for which it gives a
 fault does not load.

 @param [in] defaults : "the value of each field that a file leaves out, with no slice and no text; null for zero"
*>
fn assets::Loader json_loader(Asset* defaults = null) <Asset>
{
    assets::Loader made = loader{Asset}({ Asset::name }, &try_load_json{Asset}, &unload_fields{Asset});
    made.defaults = defaults;
    return made;
}

<*
 Says if the extension of `path` is one that the loader reads, in upper case or lower case.

 @param [&in] self
*>
fn bool Loader.can_read(&self, String path)
{
    foreach (extension : self.extensions)
    {
        if (!extension.len || path.len <= extension.len) continue;
        usz start = path.len - extension.len;
        if (path[start - 1] == '.' && !path[start..].compare_to_ignore_case(extension))
        {
            return true;
        }
    }
    return false;
}

// --- Private API ---

module magic::assets @private;
import std::collections::object, magic;

<*
 @param [&in] self
 @param [&in] other
*>
fn bool Loader.is_same(&self, assets::Loader* other)
{
    foreach (i, extension : self.extensions) if (extension != other.extensions[i]) return false;
    return self.name == other.name && self.load == other.load && self.unload == other.unload
        && self.bake == other.bake && self.defaults == other.defaults;
}

<*
 @param [&in] source
 @param [&inout] asset
*>
fn void? try_load_json(assets::Source* source, Asset* asset) <Asset>
{
    defer catch object::recursively_free{Asset}(source.registry.allocator, asset);
    try_read_json{Asset}(source.registry.allocator, (String)source.data, asset)!;
    try_use_fields{Asset}(source.registry, asset)!;
}

<*
 Checks an asset that is read, and becomes a user of the asset of each of its handles.

 @param [&inout] registry
 @param [&inout] asset
*>
fn void? try_use_fields(assets::Registry* registry, Asset* asset) <Asset>
{
    $if $defined((*asset).try_check()): asset.try_check()!; $endif
    if (load(registry, asset))
    {
        unload(registry, asset);
        return NOT_LOADED~;
    }
}

<*
 @param [&inout] registry
 @param [&inout] asset
*>
fn void unload_fields(assets::Registry* registry, Asset* asset) <Asset>
{
    unload(registry, asset);
    object::recursively_free{Asset}(registry.allocator, asset);
}
