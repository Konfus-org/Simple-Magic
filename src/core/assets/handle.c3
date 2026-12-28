<* The name of an asset, for a component or a file to hold. *>
module magic::assets;

<*
 Names an asset of the type `Asset` by the `id` in its sidecar, so that its file can move. It holds no asset and no
 memory, so a component can have one. The `id` 0 names no asset.

     assets::Handle{Material} brass = { 300085 };
*>
struct Handle <Asset>
{
    ulong id;
}

<* Gives the name of the asset type, as a sidecar has it. *>
macro String Handle.type_name(self) => Asset::name;

<* Gives the name of the asset type with its module, which no other type has. *>
macro String Handle.type_cname(self) => Asset::cname;

<*
 Gives `asset` its type back.

 @param [in] asset
*>
macro Asset* Handle.typed(self, void* asset) => (Asset*)asset;
