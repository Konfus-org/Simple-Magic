<*
 The baked form of an asset type that has no form of its own: the values of its fields one after the other, so that an
 app copies them and reads no format of a different program.
*>
module magic::assets;
import magic;

// --- Constants and faults ---

<* The baked data stops early, or it has a count that is too large. *>
excuse BAD_BAKED_DATA;

// `BakedAsset` and not `Asset`, because C3 makes each function of a module that has the same name for its type: each
// JSON asset would have a baked form too.

// --- Public API ---

<*
 Makes the loader of the struct `Asset` for a file format that only the build reads. The app reads the baked form, in
 which each handle is a user of its asset, as `assets::json_loader` says.

     assets::baked_loader{assets::Model}({ "glb", "gltf" }, &try_bake_model)

 A field can be a number, an enum, a text, a slice, or a struct or an array of them.

 @param [in] extensions : "of the files that the loader reads, without the dot"
 @param bake : "gives what `assets::bake` makes"
 @param version : "a new number after a change of `bake`, so that the cache does not count"
 @require extensions.len > 0 && extensions.len <= MAX_EXTENSIONS : "a loader has 1 to 4 extensions"
 @require bake != null
*>
fn assets::Loader baked_loader(String[] extensions, assets::BakeFn bake, ulong version = 0) <BakedAsset>
{
    assets::Loader made = loader{BakedAsset}(extensions, &try_load_baked{BakedAsset}, &unload_fields{BakedAsset}, bake);
    made.bake_version = version * 31 + baked_version{BakedAsset}();
    return made;
}

<*
 Does each bake step of the type on a copy of `asset`, and gives its baked form. The `BakeFn` of a loader from
 `assets::baked_loader` calls it.

 @param [&in] source
 @param [&in] asset : "what the file has"
 @return "from `allocator`"
*>
fn char[]? bake(assets::Source* source, Allocator allocator, BakedAsset* asset) <BakedAsset> => @pool()
{
    BakedAsset baked = *asset;
    foreach (step : source.registry.bake_steps)
    {
        if (step.name == BakedAsset::cname) step.run(source, tmem, &baked)!;
    }

    BakedWriter writer;
    write_value{BakedAsset}(&writer, &baked); // It only counts, because there is no memory yet.
    writer = { .data = alloc::new_array(allocator, char, writer.size) };
    write_value{BakedAsset}(&writer, &baked);
    return writer.data;
}

// --- Private API ---

module magic::assets @private;
import std::collections::object, std::hash::fnv64a, magic;

// --- Types ---

struct BakedWriter
{
    char[] data; // Empty to count only. Not owned.
    sz size; // What is written.
}

struct BakedReader
{
    Allocator allocator;
    char[] data; // What is not read. Not owned.
}

<*
 The `LoadFn` for what `bake` gives.

 @param [&in] source
 @param [&inout] asset
*>
fn void? try_load_baked(assets::Source* source, BakedAsset* asset) <BakedAsset>
{
    defer catch object::recursively_free{BakedAsset}(source.registry.allocator, asset);
    BakedReader reader = { source.registry.allocator, source.data };
    try_read_baked{BakedAsset}(&reader, asset)!;
    try_use_fields{BakedAsset}(source.registry, asset)!;
}

<*
 Gives a number that is new after a change of the baked form or of the fields of the type. A release bakes nothing, so
 it gives 0.
*>
fn ulong baked_version() <BakedAsset>
{
    $if build::HOT_RELOAD:
        return add_layout{BakedAsset}(fnv64a::hash($embed("baked_form.c3")));
    $else
        return 0;
    $endif
}

<* Gives `version` with the names and the kinds of all that `BakedValue` has. *>
fn ulong add_layout(ulong version) <BakedValue>
{
    version = version * 31 + (ulong)BakedValue::kind.ordinal * 31 + BakedValue::size;
    $switch BakedValue::kind:
        $case STRUCT:
            $foreach $member : BakedValue::members:
                version = add_layout{$member.type}(version * 31 + fnv64a::hash($member.name));
            $endforeach
        $case ENUM:
            foreach (name : BakedValue::names) version = version * 31 + fnv64a::hash(name);
        $case SLICE:
        $case ARRAY:
        $case VECTOR:
        $case TYPEDEF:
        $case CONSTDEF:
            version = add_layout{BakedValue::inner}(version);
        $default:
    $endswitch
    return version;
}

<* Says if a copy of the bytes of a value is a copy of the value. *>
macro bool is_flat($Type) @const
{
    $switch $Type::kind:
        $case STRUCT:
            $foreach $member : $Type::members:
                $if !is_flat($member.type): return false; $endif
            $endforeach
            return true;
        $case ARRAY:
        $case VECTOR:
        $case TYPEDEF:
        $case CONSTDEF:
            return is_flat($Type::inner);
        $case BOOL:
        $case ENUM:
        $case SIGNED_INT:
        $case UNSIGNED_INT:
        $case FLOAT:
            return true;
        $default:
            return false;
    $endswitch
}

<*
 @param [&inout] writer
 @param [&in] value
*>
fn void write_value(BakedWriter* writer, BakedValue* value) <BakedValue>
{
    $if is_flat(BakedValue):
        writer.add(value, BakedValue::size);
    $else
        $switch BakedValue::kind:
            $case STRUCT:
                $foreach $member : BakedValue::members:
                    write_value{$member.type}(writer, &value.$member);
                $endforeach
            $case ARRAY:
                foreach (&item : *value) write_value{BakedValue::inner}(writer, item);
            $case TYPEDEF:
                var $Inner = BakedValue::inner;
                write_value{$Inner}(writer, ($Inner*)value);
            $case SLICE:
                var $Item = BakedValue::inner;
                uint count = (uint)value.len;
                writer.add(&count, uint::size);
                $if is_flat($Item):
                    writer.add(value.ptr, (sz)value.len * $Item::size);
                $else
                    foreach (&item : *value) write_value{$Item}(writer, item);
                $endif
            $default:
                $error "The baked form has no place for a field of the type " +++ BakedValue::qname +++ ".";
        $endswitch
    $endif
}

<*
 @param [&inout] self
 @param [in] from
*>
fn void BakedWriter.add(&self, void* from, sz size)
{
    if (self.data.len && size) mem::copy(self.data.ptr + self.size, from, size);
    self.size += size;
}

<*
 @param [&inout] reader
 @param [&inout] value : "its slices are not freed first; the caller frees them, also after a fault"
 @return? BAD_BAKED_DATA
*>
fn void? try_read_baked(BakedReader* reader, BakedValue* value) <BakedValue>
{
    $if is_flat(BakedValue):
        reader.try_read(value, BakedValue::size)!;
    $else
        $switch BakedValue::kind:
            $case STRUCT:
                $foreach $member : BakedValue::members:
                    try_read_baked{$member.type}(reader, &value.$member)!;
                $endforeach
            $case ARRAY:
                foreach (&item : *value) try_read_baked{BakedValue::inner}(reader, item)!;
            $case TYPEDEF:
                var $Inner = BakedValue::inner;
                try_read_baked{$Inner}(reader, ($Inner*)value)!;
            $case SLICE:
                var $Item = BakedValue::inner;
                uint count;
                reader.try_read(&count, uint::size)!;
                // The least that an item takes, so that a bad count allocates nothing. One with a slice has a count.
                const sz LEAST = is_flat($Item) ? $Item::size : uint::size;
                if (count * LEAST > reader.data.len) return BAD_BAKED_DATA~;
                *value = alloc::new_array(reader.allocator, $Item, count);
                $if is_flat($Item):
                    reader.try_read(value.ptr, count * LEAST)!;
                $else
                    foreach (&item : *value) try_read_baked{$Item}(reader, item)!;
                $endif
            $default:
        $endswitch
    $endif
}

<*
 @param [&inout] self
 @param [out] to
 @return? BAD_BAKED_DATA : "the data stops before"
*>
fn void? BakedReader.try_read(&self, void* to, sz size)
{
    if (size > self.data.len) return BAD_BAKED_DATA~;
    if (!size) return;
    mem::copy(to, self.data.ptr, size);
    self.data = self.data[size..];
}
