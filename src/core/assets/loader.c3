<* The loader of one asset type: how a file becomes an asset. *>
module magic::assets;
import magic;

const usz MAX_EXTENSIONS = 4;

<* The largest alignment of an asset, which each block of the heap has. *>
const usz MAX_ALIGNMENT = 16;

<*
 Fills in `asset`, which is all zero, from the file. It frees what it allocated if it gives a fault.

 @param [&in] source
 @param [&inout] asset
*>
alias LoadFn <Asset> = fn void?(assets::Source* source, Asset* asset);

<*
 Frees what the asset owns, and releases the assets that its `LoadFn` loaded. It must not load an asset. The registry
 frees the asset itself.

 @param [&inout] registry
 @param [&inout] asset
*>
alias FreeFn <Asset> = fn void(assets::Registry* registry, Asset* asset);

<*
 @param [&in] source
 @param [&inout] asset
*>
alias LoadAnyFn @private = fn void?(assets::Source* source, void* asset);

<*
 @param [&inout] registry
 @param [&inout] asset
*>
alias FreeAnyFn @private = fn void(assets::Registry* registry, void* asset);

<* What a loader makes an asset from. It is gone when the loader returns, so copy what the asset keeps. *>
struct Source
{
    assets::Registry* registry; // Its `allocator` gives the memory of the asset. Not owned.
    String path; // Not owned.
    // The JSON of the sidecar. It is a text, because a gem cannot read an `Object` that the engine parsed: the two
    // have different type ids. Not owned.
    String settings;
    char[] data; // What the file holds. Not owned.
}

<* The functions that load and free the assets of one type. Make one with `assets::loader`. *>
struct Loader
{
    String type; // The name of the type, as a sidecar has it. Not owned.
    String cname; // The name of the type with its module. Not owned.
    String[MAX_EXTENSIONS] extensions; // Without the dot. Not owned.
    sz size;
    // The functions of the typed loader, as `void*` because the registry keeps the loaders of all types in one list.
    assets::LoadAnyFn load;
    assets::FreeAnyFn free; // Null if the assets own nothing.
}

<*
 Makes the loader of the type `Asset`.

     assets::loader{Material}({ "mat" }, &load_material, &free_material)

 @param [in] extensions : "of the files that the loader reads, without the dot"
 @param free : "null if the assets own nothing"
 @require extensions.len > 0 && extensions.len <= MAX_EXTENSIONS : "a loader has 1 to 4 extensions"
 @require load != null
*>
fn assets::Loader loader(String[] extensions, assets::LoadFn{Asset} load, assets::FreeFn{Asset} free = null) <Asset>
{
    $assert Asset::alignment <= MAX_ALIGNMENT : "The alignment of an asset must be 16 or less.";
    assets::Loader made = {
        .type = Asset::name,
        .cname = Asset::cname,
        .size = Asset::size,
        .load = (assets::LoadAnyFn)load,
        .free = (assets::FreeAnyFn)free,
    };
    made.extensions[:extensions.len] = extensions[..];
    return made;
}

<*
 Says if the extension of `path` is one that the loader reads.

 @param [&in] self
*>
fn bool Loader.can_read(&self, String path)
{
    foreach (extension : self.extensions)
    {
        if (!extension.len || path.len <= extension.len || !path.ends_with(extension)) continue;
        if (path[path.len - extension.len - 1] == '.') return true;
    }
    return false;
}
