<* Reads a value from JSON: each field of a struct gets the value with its name. *>
module magic::assets;
import std::collections::list, std::collections::object, std::core::dstring, std::encoding;
import std::encoding::json @public, magic;

// --- Types ---

<* JSON that a field keeps as text, for a part of the app that knows its type and reads it later. *>
typedef Json = inline String;

<* One name of a JSON object and its value. *>
struct JsonEntry
{
    String name; // Not owned.
    assets::Json value; // Not owned.
}

// --- Public API ---

<*
 Fills in `out` from `text`. A part that the text leaves out keeps its value, and a name that is not a field is ignored.

 A handle is the id of its asset, such as `12` or `{ "id": 12 }`, an enum is the name of its value, a vector is an
 array, and a rotation is the three angles of `maths::rotation`. A slice with one item can be the item. A slice of a
 struct that has only a `String name` and one more field can be an object, such as `{ "speed": 2 }` for an item with
 the name `speed`.

     Spell spell = DEFAULT_SPELL;
     assets::try_read_json{Spell}(allocator, `{ "damage": 8, "color": [1, 0, 0] }`, &spell)!;

 @param allocator : "gives the memory of each slice and `String`, which the caller owns, also after a fault"
 @param [&inout] out : "a slice or a `String` in it must be empty or from `allocator`"
 @return? encoding::MALFORMED_DATA, json::UNEXPECTED_CHARACTER, json::INVALID_NUMBER, json::INVALID_ESCAPE_SEQUENCE
*>
fn void? try_read_json(Allocator allocator, String text, Type* out) <Type>
{
    @stack_mem(256; Allocator stack)
    {
        json::JsonDeserializer reader = {
            .source = text,
            .allocator = allocator,
            .last_string = dstring::new_with_capacity(stack, 64),
            .flavor = JSONC,
        };
        try_read_value{Type}(&reader, out)!;
        json::skip_whitespace(&reader);
        if (reader.cursor < text.len) return json::UNEXPECTED_CHARACTER~;
    };
}

<*
 Gives the names and the values of the JSON object in `text`, in the order of the text.

 @return "in temporary memory, with values that are parts of `text`"
 @return? encoding::MALFORMED_DATA, json::UNEXPECTED_CHARACTER, json::INVALID_ESCAPE_SEQUENCE
*>
fn assets::JsonEntry[]? try_split_json(String text)
{
    json::JsonDeserializer reader = {
        .source = text,
        .allocator = tmem,
        .last_string = dstring::new_with_capacity(tmem, 64),
        .flavor = JSONC,
    };
    List{assets::JsonEntry} entries;
    entries.tinit();
    json::@read_entries(&reader; String key)
    {
        // A copy, because the key is gone after the next text that the reader reads.
        String name = key.tcopy();
        entries.push({ .name = name, .value = (assets::Json)try_skip_value(&reader)! });
    }!;
    return entries.array_view();
}

// --- Private API ---

module magic::assets @private;
import std::collections::object, std::encoding, std::encoding::json @public, std::math, magic;

<*
 The same as `json::deserialize_value` of C3, which cannot read a handle or a `Json`, and leaks the first of two values
 with one name.

 @param [&inout] reader
 @param [&inout] out
*>
fn void? try_read_value(json::JsonDeserializer* reader, Value* out) <Value>
{
    json::skip_whitespace(reader);
    $switch:
        $case is_handle(Value):
            if (json::peek_char(reader) == '{') // As the JSON writer of C3 gives it.
            {
                bool has_id; // Without it, a wrong name such as `Id` would make an empty handle.
                json::@read_entries(reader; String key)
                {
                    if (key == "id")
                    {
                        has_id = true;
                        try_read_value{ulong}(reader, &out.id)!;
                    }
                    else
                    {
                        try_skip_value(reader)!;
                    }
                }!;
                if (!has_id) return encoding::MALFORMED_DATA~;
            }
            else
            {
                try_read_value{ulong}(reader, &out.id)!;
            }
            if (out.has_failed()) return json::INVALID_NUMBER~; // No meta file can have this id.
        $case Value == maths::Quaternion:
            maths::Vector3 angles;
            try_read_value{maths::Vector3}(reader, &angles)!;
            *out = maths::rotation(...angles);
        $case Value == String:
            String text = json::parse_string(reader)!;
            replace_text(reader.allocator, out, text);
        $case Value == assets::Json:
            replace_text(reader.allocator, (String*)out, try_skip_value(reader)!);
        $default:
            $switch Value::kind:
                $case STRUCT:
                    try_read_struct{Value}(reader, out)!;
                $case SLICE:
                    object::recursively_free{Value}(reader.allocator, out);
                    *out = {};
                    try_read_slice{Value}(reader, out)!;
                $case ARRAY:
                $case VECTOR:
                    json::expect_char(reader, '[')!;
                    try_read_items{Value}(reader, out)!;
                $case TYPEDEF:
                $case CONSTDEF:
                    var $Inner = Value::inner;
                    try_read_value{$Inner}(reader, ($Inner*)out)!;
                $case BOOL:
                    *out = json::parse_bool(reader)!;
                $case ENUM:
                    *out = enum_by_name(Value, json::parse_string(reader)!) ?? encoding::MALFORMED_DATA~!;
                $case SIGNED_INT:
                $case UNSIGNED_INT:
                    bool is_float;
                    String digits = json::scan_number(reader, &is_float)!;
                    *out = string::to_integer{Value}(digits) ?? json::INVALID_NUMBER~!;
                $case FLOAT:
                    Value number = (Value)json::parse_double(reader)!;
                    if (!math::is_finite(number)) return json::INVALID_NUMBER~;
                    *out = number;
                $default:
                    return encoding::MALFORMED_DATA~; // Such as a pointer, which has no JSON.
            $endswitch
    $endswitch
}

<*
 @param [&inout] reader
 @param [&inout] out
*>
fn void? try_read_struct(json::JsonDeserializer* reader, Struct* out) <Struct>
{
    json::@read_entries(reader; String key)
    {
        bool is_field;
        $foreach $member : Struct::members:
            // The key is gone after the read.
            if (!is_field && key == $member.name)
            {
                is_field = true;
                try_read_value{$member.type}(reader, &out.$member)!;
            }
        $endforeach
        if (!is_field) try_skip_value(reader)!;
    }!;
}

<*
 @param [&inout] reader
 @param [&inout] out : "empty"
*>
fn void? try_read_slice(json::JsonDeserializer* reader, Slice* out) <Slice>
{
    var $Item = Slice::inner;
    char first = json::peek_char(reader);
    if (first == '[')
    {
        *out = alloc::new_array(reader.allocator, $Item, json::scan_array_len(reader)!);
        return try_read_items{Slice}(reader, out);
    }
    $if is_named($Item):
        if (first == '{') return try_read_named{Slice}(reader, out);
    $endif
    *out = alloc::new_array(reader.allocator, $Item, 1);
    try_read_value{$Item}(reader, &out.[0])!;
}

<* Says if the type has only a `String name` and one more field. *>
macro bool is_named($Type) @const
{
    return $Type::kind == STRUCT &&& !is_handle($Type) &&& $Type::members.len == 2
        &&& $Type::members[0].name == "name" &&& $Type::members[0].type == String;
}

<*
 Reads an object into items that have a name.

 @param [&inout] reader
 @param [&inout] out : "empty"
*>
fn void? try_read_named(json::JsonDeserializer* reader, Named* out) <Named>
{
    var $Item = Named::inner;
    sz start = reader.cursor;
    sz count;
    json::@read_entries(reader; String ignored)
    {
        try_skip_value(reader)!;
        count++;
    }!;
    reader.cursor = start;

    *out = alloc::new_array(reader.allocator, $Item, count);
    sz i;
    json::@read_entries(reader; String name)
    {
        if (i >= out.len) return encoding::MALFORMED_DATA~;
        out.[i].name = name.copy(reader.allocator);
        $foreach $member : $Item::members:
            $if $member.name != "name": try_read_value{$member.type}(reader, &out.[i].$member)!; $endif
        $endforeach
        i++;
    }!;
}

<*
 Reads the items of an array and its end.

 @param [&inout] reader : "after the `[`"
 @param [&inout] out
 @return? encoding::MALFORMED_DATA : "the text has more items than `out`"
*>
fn void? try_read_items(json::JsonDeserializer* reader, Array* out) <Array>
{
    for (usz i = 0; json::peek_char(reader) != ']'; i++)
    {
        if (i)
        {
            json::expect_char(reader, ',')!;
            if (json::peek_char(reader) == ']') break;
        }
        if (i >= out.len) return encoding::MALFORMED_DATA~;
        try_read_value{Array::inner}(reader, &out.[i])!;
    }
    json::expect_char(reader, ']')!;
}

<*
 @param [&inout] reader
 @return "the JSON of the value, a part of the text of the reader"
*>
fn String? try_skip_value(json::JsonDeserializer* reader)
{
    char first = json::peek_char(reader);
    sz start = reader.cursor;
    if (first == '"' || first == '[' || first == '{')
    {
        json::@skip_json_value(reader)!;
    }
    else
    {
        // C3 takes a comment directly after a number as a part of the number.
        while (reader.cursor < reader.source.len && !is_end_of_word(reader.source[reader.cursor])) reader.cursor++;
    }
    // The cursor is past the end when an array or an object has no end.
    if (reader.cursor > reader.source.len || reader.cursor == start) return encoding::MALFORMED_DATA~;
    return reader.source[start:reader.cursor - start];
}

<* Says if a number, `true`, `false` or `null` ends before this character. *>
fn bool is_end_of_word(char c)
{
    switch (c)
    {
        case ',':
        case '}':
        case ']':
        case '/':
        case ' ':
        case '\t':
        case '\n':
        case '\r':
            return true;
        default:
            return false;
    }
}

<* @param [&inout] out *>
fn void replace_text(Allocator allocator, String* out, String text)
{
    object::recursively_free{String}(allocator, out);
    *out = text.copy(allocator);
}
