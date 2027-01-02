<* Tests of `assets::try_read_json`: how each kind of field gets its value. *>
module magic::tests::assets;
import std::encoding, std::encoding::json, magic;

// --- Types ---

enum Mood
{
    CALM,
    ANGRY,
}

<* A struct with a field of each kind. *>
struct Beast
{
    String name; // Owned.
    assets::Json memory; // Owned.
    uint[] eggs; // Owned.
    assets::Handle{Note} song;
    maths::Vector3 place;
    char[2] legs;
    maths::Quaternion head;
    float speed;
    Mood mood;
    bool is_tame;
    void* brain; // Not owned.
    Trait[] traits; // Owned.
}

struct Trait
{
    String name; // Owned.
    float[] numbers; // Owned.
}

typedef Metres = float;

<* A struct with a type that has a different type in it, and a slice whose items have no name. *>
struct Wall
{
    Metres height;
    Size[] bricks; // Owned.
}

struct Size
{
    String label; // Owned.
    float width;
}

enum Mood2
{
    GLAD,
    SAD,
}

<* A value with a field of each kind that a trait can have. *>
struct Written
{
    int age;
    Mood2 mood;
    maths::Vector3 place;
    String name;
    float[] lengths;
    ushort[2] pairs;
    assets::Handle{assets::Texture} icon;
    bool is_dry;
    double exact;
}

// --- Public API ---

fn void json_fills_in_each_kind_of_field() @test
{
    Beast beast;
    defer free(&beast);

    bool is_read = @ok(try_read(`{
        "name": "Rex", "eggs": [1, 2], "song": 7,
        "place": [1, 2.5, -3], "legs": [4, 5], "head": [10, 20, 30], "speed": 1e1,
        "mood": "ANGRY", "is_tame": true
    }`, &beast));
    test::eq(is_read, true);

    test::eq(beast.name, "Rex");
    test::eq(beast.eggs[1], 2u);
    test::eq(beast.song.id, 7UL);
    test::eq(beast.place, (maths::Vector3){ 1, 2.5, -3 });
    test::eq(beast.legs[1], (char)5);
    test::eq(beast.head.v, maths::rotation(10, 20, 30).v);
    test::eq(beast.speed, 10.0f);
    test::eq(beast.mood, Mood.ANGRY);
    test::eq(beast.is_tame, true);
}

fn void a_field_that_json_leaves_out_keeps_its_value() @test
{
    Beast beast = { .speed = 3, .place = { 1, 1, 1 } };

    bool is_read = @ok(try_read(`{ "place": [5] }`, &beast));
    test::eq(is_read, true);

    test::eq(beast.speed, 3.0f);
    test::eq(beast.place, (maths::Vector3){ 5, 1, 1 });
}

fn void a_json_field_keeps_the_text_of_its_value() @test
{
    Beast beast;
    defer free(&beast);

    bool is_read = @ok(try_read(`{ "memory": { "food": ["}"] }, "speed": 2 }`, &beast));
    test::eq(is_read, true);

    test::eq((String)beast.memory, `{ "food": ["}"] }`);
    test::eq(beast.speed, 2.0f);
}

fn void an_object_fills_in_a_slice_of_things_with_a_name() @test
{
    Beast beast;
    defer free(&beast);

    bool is_read = @ok(try_read(`{ "traits": { "size": [2, 3], "age": 7 }, "speed": 2 }`, &beast));
    test::eq(is_read, true);

    test::eq(beast.traits.len, 2);
    test::eq(beast.traits[0].name, "size");
    test::eq(beast.traits[0].numbers[1], 3.0f);
    test::eq(beast.traits[1].name, "age");
    test::eq(beast.traits[1].numbers[0], 7.0f);
    test::eq(beast.speed, 2.0f);
}

fn void an_empty_object_makes_an_empty_slice() @test
{
    Beast beast;
    defer free(&beast);

    test::eq(@ok(try_read(`{ "traits": {}, "speed": 2 }`, &beast)), true);

    test::eq(beast.traits.len, 0);
    test::eq(beast.speed, 2.0f);
}

fn void a_wrong_value_in_an_object_of_things_gives_a_fault() @test
{
    test::eq(fault_of(`{ "traits": { "size": 1, "age": "old" } }`), json::INVALID_NUMBER);
    test::eq(@ok(fault_or_ok(`{ "traits": { "size": 1`)), false);
}

fn void a_comment_can_be_directly_after_a_value_in_an_object() @test
{
    Beast beast;
    defer free(&beast);

    test::eq(@ok(try_read("{ \"traits\": { \"size\": 1// small\n, \"age\": 7/* old */ } }", &beast)), true);

    test::eq(beast.traits.len, 2);
    test::eq(beast.traits[1].numbers[0], 7.0f);
}

fn void a_comment_that_looks_like_an_open_one_hides_no_entry() @test
{
    Beast beast;
    defer free(&beast);

    bool is_read = @ok(try_read("{ \"traits\": { \"a\": 1//, /*\n, \"b\": 2, \"c\": 3 /* */ } }", &beast));

    test::eq(is_read, true);
    test::eq(beast.traits.len, 3);
}

fn void a_slice_with_one_item_can_be_the_item() @test
{
    Beast beast;
    defer free(&beast);

    test::eq(@ok(try_read(`{ "eggs": 4 }`, &beast)), true);

    test::eq(beast.eggs.len, 1);
    test::eq(beast.eggs[0], 4u);
}

fn void a_name_that_is_no_field_is_ignored() @test
{
    Beast beast;

    bool is_read = @ok(try_read(`{ "wings": [{}, 2], "speed": 2 }`, &beast));
    test::eq(is_read, true);

    test::eq(beast.speed, 2.0f);
}

fn void the_last_of_two_values_with_one_name_wins() @test
{
    Beast beast;
    defer free(&beast); // The test runner finds the memory of the first values if nothing frees it.

    bool is_read = @ok(try_read(`{ "name": "Rex", "name": "Max", "eggs": [1], "eggs": [2, 3] }`, &beast));
    test::eq(is_read, true);

    test::eq(beast.name, "Max");
    test::eq(beast.eggs.len, 2);
}

fn void a_value_that_does_not_fit_its_field_gives_a_fault() @test
{
    test::eq(fault_of(`{ "legs": [1, 2, 3] }`), encoding::MALFORMED_DATA);
    test::eq(fault_of(`{ "legs": [256] }`), json::INVALID_NUMBER);
    test::eq(fault_of(`{ "song": -1 }`), json::INVALID_NUMBER);
    test::eq(fault_of(`{ "song": 9223372036854775809 }`), json::INVALID_NUMBER); // More than an id can be.
    test::eq(fault_of(`{ "speed": 1e60 }`), json::INVALID_NUMBER);
    test::eq(fault_of(`{ "mood": "HUNGRY" }`), encoding::MALFORMED_DATA);
    test::eq(fault_of(`{ "brain": 1 }`), encoding::MALFORMED_DATA);
    test::eq(fault_of(`{ "name": 1 }`), json::UNEXPECTED_CHARACTER);
}

fn void split_json_gives_each_name_with_its_value() @test => @pool()
{
    assets::JsonEntry[] entries = assets::try_split_json(`{ "a\u0062": "x", "b": [1, 2] }`) ?? {};

    test::eq(entries.len, 2);
    test::eq(entries[0].name, "ab");
    test::eq((String)entries[0].value, `"x"`);
    test::eq((String)entries[1].value, `[1, 2]`);
}

fn void json_that_is_cut_off_gives_a_fault() @test
{
    test::eq(@ok(fault_or_ok(`{ "memory": { "food": [`)), false);
    test::eq(@ok(fault_or_ok(`{ "eggs": [1, `)), false);
    test::eq(@ok(fault_or_ok(`{ "eggs": [1]`)), false);
    test::eq(@ok(fault_or_ok(`{ "eggs": [1], "eggs": "x" }`)), false); // The first value is gone before the second.
    test::eq(@ok(fault_or_ok(`{ "speed":`)), false);
    test::eq(@ok(fault_or_ok("")), false);
}

fn void text_after_the_json_gives_a_fault() @test
{
    test::eq(fault_of(`{} {}`), json::UNEXPECTED_CHARACTER);
}

fn void json_reads_a_type_with_its_own_name_as_the_type_in_it() @test
{
    Wall wall;

    test::eq(@ok(assets::try_read_json{Wall}(mem, `{ "height": 2.5 }`, &wall)), true);

    test::eq((float)wall.height, 2.5f);
}

fn void an_object_is_one_item_if_the_items_have_no_name() @test
{
    Wall wall;
    defer
    {
        foreach (brick : wall.bricks) alloc::free(mem, brick.label);
        alloc::free(mem, wall.bricks);
    }

    bool is_read = @ok(assets::try_read_json{Wall}(mem, `{ "bricks": { "label": "a", "width": 2 } }`, &wall));
    test::eq(is_read, true);

    test::eq(wall.bricks.len, 1);
    test::eq(wall.bricks[0].label, "a");
    test::eq(wall.bricks[0].width, 2.0f);
}

fn void an_array_can_end_with_a_comma() @test
{
    Beast beast;

    test::eq(@ok(try_read(`{ "legs": [4, 5,] }`, &beast)), true);

    test::eq(beast.legs[1], (char)5);
}

fn void a_handle_can_be_its_id_or_an_object_with_the_id() @test
{
    String[*] texts = {
        `{ "song": 12 }`,
        `{ "song": { "id": 12 } }`,
        `{ "song": { "title": "Roar", "id": 12 } }`,
    };
    foreach (text : texts)
    {
        Beast beast;
        defer free(&beast);

        try_read(text, &beast)!!;

        test::eq(beast.song.id, 12UL);
    }
}

fn void an_object_with_a_wrong_id_is_no_handle() @test
{
    test::ne(fault_of(`{ "song": { "id": "12" } }`), (fault){});
    test::ne(fault_of(`{ "song": {} }`), (fault){});
    test::ne(fault_of(`{ "song": { "Id": 12 } }`), (fault){});
    test::ne(fault_of(`{ "song": { "id": -1 } }`), (fault){});
    test::ne(fault_of(`{ "song": { "id": 12 }`), (fault){});
}

<* The baker writes a trait with the JSON writer of C3, and the app reads it with `try_read_json`. *>
fn void try_read_json_reads_what_the_json_writer_of_c3_gives() @test => @pool()
{
    float[*] lengths = { 1.00000012, -2.5e-20 }; // The first one needs 9 digits.
    Written value = {
        .age = -7,
        .mood = Mood2.SAD,
        .place = { 1, 2, 3 },
        .name = "a \"b\" \\ \n\x01",
        .lengths = &lengths,
        .pairs = { 5, 6 },
        .icon = { 12 },
        .is_dry = true,
        .exact = 0.30000000000000004, // It needs 17 digits.
    };
    DString text;
    text.tinit();

    json::marshal_to(&text, value)!!;
    Written back;
    assets::try_read_json{Written}(tmem, text.str_view(), &back)!!;

    test::eq(back.age, value.age);
    test::eq(back.mood, value.mood);
    test::eq(back.place, value.place);
    test::eq(back.name, value.name);
    test::eq(back.lengths.len, 2);
    test::eq(back.lengths[0], lengths[0]);
    test::eq(back.lengths[1], -2.5e-20f);
    test::eq(back.pairs[1], (ushort)6);
    test::eq(back.icon.id, 12UL);
    test::eq(back.is_dry, true);
    test::eq(back.exact, value.exact);
}

// --- Private API ---

<* @param [&inout] beast *>
fn void? try_read(String text, Beast* beast) => assets::try_read_json{Beast}(mem, text, beast);

<* @param [&inout] beast *>
fn void free(Beast* beast)
{
    alloc::free(mem, beast.name);
    alloc::free(mem, (String)beast.memory);
    alloc::free(mem, beast.eggs);
    foreach (trait : beast.traits)
    {
        alloc::free(mem, trait.name);
        alloc::free(mem, trait.numbers);
    }
    alloc::free(mem, beast.traits);
}

fn void? fault_or_ok(String text)
{
    Beast beast;
    defer free(&beast);
    try_read(text, &beast)!;
}

fn fault fault_of(String text) => @catch(fault_or_ok(text));
