<*
 The files that the baker writes for an asset type with no format of its own: the fields of the struct as bytes, because
 JSON is slow for a large asset, such as a model. What a person writes stays JSON.
*>
module magic::assets;

// --- Constants and faults ---

<* The file has the fields of an older struct. The asset must bake again. *>
excuse OLD_FIELDS;

// --- Private API ---

module magic::assets @private;
import std::core::dstring, std::encoding, std::hash::fnv64a, magic;

<* The start of a baked file. No JSON starts like this. After it comes the number that `layout_of` gives. *>
const String BYTES_MARK = "Magic bytes 1\n";

<*
 Writes an asset so that `try_read_bytes` makes it again.

 @param [&in] asset
 @param [&inout] out
*>
fn void save_bytes(Saved* asset, DString* out) <Saved>
{
    out.append(BYTES_MARK);
    append_bytes(out, &&layout_of{Saved}(), ulong::size);
    append_value{Saved}(out, asset);
}

<*
 @param allocator : "gives the memory of each slice, which the caller owns, also after a fault"
 @param [in] data : "starts with `BYTES_MARK`"
 @param [&inout] out : "each slice in it must be empty"
 @return? OLD_FIELDS, encoding::MALFORMED_DATA
*>
fn void? try_read_bytes(Allocator allocator, char[] data, Read* out) <Read>
{
    char[] rest = data[BYTES_MARK.len..];
    ulong layout;
    try_take_bytes(&rest, &layout, ulong::size)!;
    if (layout != layout_of{Read}()) return OLD_FIELDS~;
    try_take_value{Read}(allocator, &rest, out)!;
    if (rest.len) return encoding::MALFORMED_DATA~;
}

<* Gives a number that is new after a change of a field of the type, or of a type in it. *>
fn ulong layout_of() <Laid>
{
    ulong layout = (ulong)Laid::size * 31 + (ulong)Laid::kind;
    $switch Laid::kind:
        $case STRUCT:
            $foreach $member : Laid::members:
                layout = layout * 31 + fnv64a::hash($member.name);
                layout = layout * 31 + layout_of{$member.type}();
            $endforeach
        $case ENUM:
            foreach (value : Laid::values) layout = layout * 31 + fnv64a::hash(value.description);
        $case SLICE:
        $case ARRAY:
        $case VECTOR:
        $case TYPEDEF:
        $case CONSTDEF:
            var $Item = Laid::inner;
            layout = layout * 31 + layout_of{$Item}();
        $default:
    $endswitch
    return layout;
}

<*
 @param [&inout] out
 @param [&in] value
*>
fn void append_value(DString* out, Put* value) <Put>
{
    $switch:
        $case is_handle(Put):
            append_bytes(out, &&value.asset_id(), ulong::size); // Without the mark of a handle that failed.
        $case is_plain(Put):
            append_bytes(out, value, Put::size);
        $default:
            $switch Put::kind:
                $case STRUCT:
                    $foreach $member : Put::members:
                        append_value{$member.type}(out, &value.$member);
                    $endforeach
                $case SLICE:
                    var $Item = Put::inner;
                    append_bytes(out, &&(ulong)value.len, ulong::size);
                    $if is_plain($Item):
                        append_bytes(out, value.ptr, (sz)value.len * $Item::size);
                    $else
                        foreach (&item : *value) append_value{$Item}(out, item);
                    $endif
                $case ARRAY:
                    var $Item = Put::inner;
                    foreach (&item : *value) append_value{$Item}(out, item);
                $case TYPEDEF:
                $case CONSTDEF:
                    var $Item = Put::inner;
                    append_value{$Item}(out, ($Item*)value);
                $case BOOL:
                    out.append_char(*value ? 1 : 0);
                $case ENUM:
                    append_bytes(out, &&(uint)value.ordinal, uint::size);
                $default:
                    $error "An asset cannot have a field of this type, such as a pointer.";
            $endswitch
    $endswitch
}

<*
 Fills in `out` from the first bytes of `data`, and takes them away from there.

 @param [&inout] data
 @param [&inout] out
 @return? encoding::MALFORMED_DATA
*>
fn void? try_take_value(Allocator allocator, char[]* data, Taken* out) <Taken>
{
    $switch:
        $case is_plain(Taken):
            try_take_bytes(data, out, Taken::size)!;
        $default:
            $switch Taken::kind:
                $case STRUCT:
                    $foreach $member : Taken::members:
                        try_take_value{$member.type}(allocator, data, &out.$member)!;
                    $endforeach
                $case SLICE:
                    var $Item = Taken::inner;
                    ulong count;
                    try_take_bytes(data, &count, ulong::size)!;
                    // Before it gets the memory, because a wrong count can want more than there is.
                    if (count > data.len / least_size($Item)) return encoding::MALFORMED_DATA~;
                    *out = alloc::new_array(allocator, $Item, (sz)count);
                    $if is_plain($Item):
                        try_take_bytes(data, out.ptr, (sz)count * $Item::size)!;
                    $else
                        foreach (&item : *out) try_take_value{$Item}(allocator, data, item)!;
                    $endif
                $case ARRAY:
                    var $Item = Taken::inner;
                    foreach (&item : *out) try_take_value{$Item}(allocator, data, item)!;
                $case TYPEDEF:
                $case CONSTDEF:
                    var $Item = Taken::inner;
                    try_take_value{$Item}(allocator, data, ($Item*)out)!;
                $case BOOL:
                    char byte;
                    try_take_bytes(data, &byte, 1)!;
                    *out = byte != 0;
                $case ENUM:
                    uint ordinal;
                    try_take_bytes(data, &ordinal, uint::size)!;
                    if (ordinal >= Taken::len) return encoding::MALFORMED_DATA~;
                    *out = (Taken)ordinal;
                $default:
                    $error "An asset cannot have a field of this type, such as a pointer.";
            $endswitch
    $endswitch
}

<*
 Says if the memory of a value is all that it is, so that many copy at once. Not for a handle, a bool or an enum, which
 need a look at each one, or for a struct with a gap between its fields.
*>
macro bool is_plain($Type) @const
{
    $if $Type == maths::Quaternion: return true; $endif
    $switch $Type::kind:
        $case SIGNED_INT:
        $case UNSIGNED_INT:
        $case FLOAT:
            return true;
        $case VECTOR:
            return $Type::inner == bool ||| is_plain($Type::inner);
        $case ARRAY:
        $case TYPEDEF:
            return is_plain($Type::inner);
        $case STRUCT:
            $if is_handle($Type): return false; $endif
            sz $size = 0;
            $foreach $member : $Type::members:
                $if !is_plain($member.type): return false; $endif
                var $Member = $member.type;
                $size += $Member::size;
            $endforeach
            return $size == $Type::size;
        $default:
            return false;
    $endswitch
}

<* Gives the number of bytes that a value has in the file, with no item in each slice. *>
macro usz least_size($Type) @const
{
    $if is_handle($Type) ||| is_plain($Type): return $Type::size; $endif
    $switch $Type::kind:
        $case STRUCT:
            usz $size = 0;
            $foreach $member : $Type::members: $size += least_size($member.type); $endforeach
            return $size;
        $case SLICE:
            return ulong::size;
        $case ARRAY:
            return $Type::len * least_size($Type::inner);
        $case TYPEDEF:
        $case CONSTDEF:
            return least_size($Type::inner);
        $case ENUM:
            return uint::size;
        $default:
            return 1;
    $endswitch
}

<*
 @param [&inout] out
 @param [in] data
*>
fn void append_bytes(DString* out, void* data, sz size) => out.append((String)((char*)data)[:size]);

<*
 Copies the first bytes of `data` to `out`, and takes them away from there.

 @param [&inout] data
 @param [out] out
 @return? encoding::MALFORMED_DATA
*>
fn void? try_take_bytes(char[]* data, void* out, sz size)
{
    if (size > (sz)data.len) return encoding::MALFORMED_DATA~;
    if (size) mem::copy(out, data.ptr, size);
    *data = (*data)[size..];
}
