<* The name of an asset, for a component or a file to hold. *>
module magic::assets;

// --- Types ---

<*
 Names an asset of the type `Asset` by the `id` in its sidecar, so that its file can move. It holds no asset and no
 memory, so a component can have one. The `id` 0 names no asset.

     assets::Handle{Material} brass = { 300085 };
*>
struct Handle <Asset>
{
    ulong id;
}

// --- Methods and internal helpers ---

<* Gives the name of the asset type with its module, such as `magic.assets.Material`. No other type has this name. *>
macro String Handle.type_name(self) => Asset::cname;

<*
 Gives `asset` its type back.

 @param [in] asset
*>
macro Asset* Handle.typed(self, void* asset) => (Asset*)asset;
