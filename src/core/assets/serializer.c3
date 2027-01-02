<* The serializer of one asset type: how a file becomes an asset, and an asset a file. *>
module magic::assets;
import std::collections::object, std::core::dstring, std::hash::fnv64a, magic;

// --- Constants and faults ---

const usz MAX_EXTENSIONS = 4;

<* The largest alignment of an asset, which each block of the heap has. *>
const usz MAX_ALIGNMENT = 16;

// --- Types ---

<* What a serializer makes an asset from. It is gone when the serializer returns, so copy what the asset keeps. *>
struct Source
{
    assets::Registry* registry; // Its `allocator` gives the memory of the asset. Not owned.
    ulong id; // Of the asset.
    String path; // Not owned.
    // The JSON of the meta file. It is a text, because a gem cannot read an `Object` that the engine parsed: the two
    // have different type ids. Not owned.
    String meta;
    char[] data; // What the file holds. Not owned.
}

<*
 The functions that load, unload and save the assets of one type, for some extensions. Make one with
 `assets::serializer` or `assets::json_serializer`. A type can have a serializer for each of its file formats.
*>
struct Serializer
{
    TypeId type; // The asset type.
    String name; // Of the asset type, with its module. Not owned.
    String[MAX_EXTENSIONS] extensions; // Without the dot. Not owned.
    sz size; // Of the asset type.
    // `void` in place of the type, because the registry keeps the serializers of all types in one list.
    assets::LoadFn{void} load;
    assets::UnloadFn{void} unload; // Null if the assets own nothing.
    assets::SaveFn{void} save; // Null if it can only load, such as a picture.
    ulong version;
    bool needs_baker; // A file of it is of no use before a baker of the type changes it, such as the text of a shader.
    void* defaults; // What a new asset starts as. Null for an asset that is all zero. Not owned.
}

// `Loaded` and not `Asset`, because `LoadFn{void}` would also make each function of `Asset` for `void`.

<*
 Fills in `asset`, which has the defaults of the serializer, from the file. It frees what it allocated if it gives a
 fault.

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

<*
 Writes the asset as a file from which the `LoadFn` of the same serializer makes it again.

 @param [&in] asset
 @param [&inout] out
*>
alias SaveFn <Loaded> = fn void(Loaded* asset, DString* out);

// --- Public API ---

<*
 Makes a serializer of the type `Asset` for a file format. If the type has a method
 `fn void save(&self, DString* out)`, the serializer can save it too.

     assets::serializer{Model}({ "glb", "gltf" }, &try_load_model, &unload_model)

 @param [in] extensions : "of the files that the serializer reads, without the dot"
 @param unload : "null if the assets own nothing"
 @param version : "a new number after a change of `load` or of the method `save`, so that the assets bake again"
 @require extensions.len > 0 && extensions.len <= MAX_EXTENSIONS : "a serializer has 1 to 4 extensions"
 @require load != null
*>
fn assets::Serializer serializer(
    String[] extensions,
    assets::LoadFn{Asset} load,
    assets::UnloadFn{Asset} unload = null,
    ulong version = 0
) <Asset>
{
    $assert Asset::alignment <= MAX_ALIGNMENT : "The alignment of an asset must be 16 or less.";
    assets::Serializer made = {
        .type = type_id(Asset),
        .name = Asset::cname,
        .size = Asset::size,
        .load = (assets::LoadFn{void})load,
        .unload = (assets::UnloadFn{void})unload,
        .version = version,
    };
    made.extensions[:extensions.len] = extensions[..];
    $if $defined(Asset.save):
        assets::SaveFn{Asset} save = &Asset.save;
        made.save = (assets::SaveFn{void})save;
    $endif
    return made;
}

<*
 Makes the serializer of the struct `Asset` for the files that have the name of the type as the extension. A person
 writes them in JSON. The baker writes them as bytes, which load faster, or with the method `save` of the type, if it
 has one. A field cannot be a pointer, a `bitstruct`, or a struct with one of them, such as a `HashMap`.

 `assets::try_read_json` says how a field gets its value.

     struct Spell { String name; float damage; assets::Handle{assets::Texture} icon; }

     app.assets.register_serializer(assets::json_serializer{Spell}()); // Reads `fireball.spell`:
     // { "name": "Fireball", "damage": 8, "icon": 12 }

 The spell is a user of its icon until it unloads. It does not load if `assets::load` cannot use a handle, such as an
 `icon` that is the id of a model. If the type has a method `fn void? try_check(&self)`, an asset for which it gives a
 fault does not load.

 @param [in] defaults : "the value of each field that a file leaves out, with no slice and no text; null for zero"
*>
fn assets::Serializer json_serializer(Asset* defaults = null) <Asset>
{
    assets::Serializer made = serializer{Asset}(
        { Asset::name },
        &try_load_fields{Asset},
        &unload_fields{Asset},
        layout_of{Asset}()
    );
    made.defaults = defaults;
    if (defaults)
    {
        // A baked file has the value of each field that the person left out.
        @pool()
        {
            DString file;
            file.tinit();
            save_bytes{Asset}(defaults, &file);
            made.version = made.version * 31 + fnv64a::hash(file.str_view());
        };
    }
    if (!made.save)
    {
        assets::SaveFn{Asset} save = &save_bytes{Asset};
        made.save = (assets::SaveFn{void})save;
    }
    return made;
}

<*
 Says if the extension of `path` is one that the serializer reads, in upper case or lower case.

 @param [&in] self
*>
fn bool Serializer.can_read(&self, String path)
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
fn bool Serializer.is_same(&self, assets::Serializer* other)
{
    foreach (i, extension : self.extensions) if (extension != other.extensions[i]) return false;
    return self.type == other.type && self.load == other.load && self.unload == other.unload
        && self.defaults == other.defaults;
}

<*
 @param [&in] source
 @param [&inout] asset
*>
fn void? try_load_fields(assets::Source* source, Asset* asset) <Asset>
{
    Allocator allocator = source.registry.allocator;
    defer catch object::recursively_free{Asset}(allocator, asset);
    if (((String)source.data).starts_with(BYTES_MARK))
    {
        try_read_bytes{Asset}(allocator, source.data, asset)!;
    }
    else
    {
        try_read_json{Asset}(allocator, (String)source.data, asset)!;
    }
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
