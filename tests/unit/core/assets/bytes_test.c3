<* Tests of the bytes that the baker writes: a struct comes back as it was, and a wrong file gives a fault. *>
module magic::tests::assets::bytes;
import std::collections::object, std::core::dstring, std::encoding, magic;
import magic::assets @public;

// --- Types ---

enum Weather
{
    SUN,
    RAIN,
}

typedef Metres = float;

struct Leaf
{
    char side;
    int size; // After a gap, which has no value.
}

struct Branch
{
    String name; // Owned.
    Point[] knots; // Owned.
}

struct Point
{
    float x;
    float y;
}

<* A struct with each kind of field. *>
struct Tree
{
    String name; // Owned.
    Point[] roots; // Owned.
    Leaf[] leaves; // Owned.
    String[] words; // Owned.
    assets::Json raw; // Owned.
    assets::Handle{assets::Texture} bark;
    assets::Handle{assets::Texture}[2] moss;
    maths::Quaternion turn;
    maths::Vector3 place;
    Weather[] days; // Owned.
    Weather weather;
    bool is_old;
    Metres height;
    Branch[] branches; // Owned.
    bool[<2>] sides;
}

struct OldPoint
{
    float x;
    float z;
}

<* The same as a point, but for the type of one field. *>
struct WholePoint
{
    float x;
    int y;
}

enum OldWeather
{
    SUN,
    SNOW,
}

// --- Public API ---

fn void a_struct_comes_back_as_it_was() @test
{
    @with_tree(; Tree* tree, char[] data)
    {
        Tree back;
        defer object::recursively_free{Tree}(mem, &back);

        assets::try_read_bytes{Tree}(mem, data, &back)!!;

        test::eq(back.name, "Fir");
        test::eq(back.roots.len, 2);
        test::eq(back.roots[1].y, 4f);
        test::eq(back.leaves[1].side, (char)8);
        test::eq(back.leaves[1].size, -9);
        test::eq(back.words[0], "");
        test::eq(back.words[1], "a\0b");
        test::eq((String)back.raw, `{ "a": 1 }`);
        test::eq(back.bark.id, 12UL);
        test::eq(back.moss[1].id, 14UL);
        test::eq(back.turn.v, tree.turn.v);
        test::eq(back.place, tree.place);
        test::eq(back.days[1], Weather.RAIN);
        test::eq(back.weather, Weather.RAIN);
        test::eq(back.is_old, true);
        test::eq((float)back.height, 2.5f);
        test::eq(back.branches[0].name, "Twig");
        test::eq(back.branches[0].knots[1].x, 3f);
        test::eq(back.sides[1], true);
    };
}

<* The mark of a handle that failed is for the app that runs. An asset can have the id in the next one. *>
fn void a_handle_that_failed_keeps_its_id() @test
{
    @with_tree(; Tree* tree, char[] data)
    {
        tree.bark.id |= assets::FAILED_BIT;
        DString file;
        file.init(mem);
        defer file.free();
        assets::save_bytes{Tree}(tree, &file);

        test::eq(file.str_view(), (String)data);
    };
}

fn void bytes_that_stop_early_or_go_on_are_wrong() @test
{
    @with_tree(; Tree* tree, char[] data)
    {
        for (usz size = assets::BYTES_MARK.len; size < data.len; size++)
        {
            test::eq(fault_of(data[:size]), encoding::MALFORMED_DATA);
        }
        String longer = ((String)data).concat(mem, "x");
        defer longer.free(mem);
        test::eq(fault_of((char[])longer), encoding::MALFORMED_DATA);
    };
}

<* Without the check, a small file could want a lot of memory. *>
fn void least_size_is_what_an_item_has_in_the_file() @test
{
    test::eq(assets::least_size(Point), 8UL);
    test::eq(assets::least_size(Leaf), 5UL);
    test::eq(assets::least_size(String), 8UL);
    test::eq(assets::least_size(Branch), 16UL);
    test::eq(assets::least_size(assets::Mesh), 20UL);
    test::eq(assets::least_size(Weather[3]), 12UL);
    test::eq(assets::least_size(assets::Handle{assets::Texture}), 8UL);
    test::eq(assets::least_size(bool), 1UL);
    test::eq(assets::least_size(Metres), 4UL);
}

fn void a_count_that_is_too_large_gets_no_memory() @test
{
    DString file;
    file.init(mem);
    defer file.free();
    Branch[] branches = alloc::new_array(mem, Branch, 2);
    defer free(branches.ptr);
    assets::save_bytes{Branch[]}(&branches, &file);
    file.set(assets::BYTES_MARK.len + ulong::size, 3); // Three branches need more than the 32 bytes that follow.
    Branch[] back;

    test::@error(assets::try_read_bytes{Branch[]}(mem, (char[])file.str_view(), &back), encoding::MALFORMED_DATA);

    test::eq(back.ptr, null);
}

fn void an_enum_with_no_such_value_is_wrong() @test
{
    DString file;
    file.init(mem);
    defer file.free();
    Weather weather = RAIN;
    assets::save_bytes{Weather}(&weather, &file);
    file.set(file.len() - uint::size, 2);

    test::@error(assets::try_read_bytes{Weather}(mem, (char[])file.str_view(), &weather), encoding::MALFORMED_DATA);
}

fn void the_bytes_of_an_older_struct_are_old() @test
{
    DString file;
    file.init(mem);
    defer file.free();
    OldPoint old = { 1, 2 };
    assets::save_bytes{OldPoint}(&old, &file);
    Point point;

    test::@error(assets::try_read_bytes{Point}(mem, (char[])file.str_view(), &point), assets::OLD_FIELDS);
}

fn void the_layout_is_new_after_each_change_of_a_type() @test
{
    ulong point = assets::layout_of{Point}();

    test::eq(assets::layout_of{Point}(), point);
    test::ne(assets::layout_of{OldPoint}(), point);
    test::ne(assets::layout_of{WholePoint}(), point);
    test::ne(assets::layout_of{float}(), assets::layout_of{int}());
    test::ne(assets::layout_of{float}(), assets::layout_of{double}());
    test::ne(assets::layout_of{Point[]}(), assets::layout_of{OldPoint[]}());
    test::ne(assets::layout_of{Weather}(), assets::layout_of{OldWeather}());
}

<* The baker sees the version, so it bakes the assets of a changed struct again. *>
fn void the_version_of_a_json_serializer_is_new_after_a_change_of_the_type() @test
{
    test::ne(assets::json_serializer{Point}().version, assets::json_serializer{OldPoint}().version);
}

<* The bytes have the value of a field that the person left out. *>
fn void the_version_of_a_json_serializer_is_new_after_a_change_of_the_defaults() @test
{
    Point first = { 1, 2 };
    Point second = { 1, 3 };
    ulong version = assets::json_serializer{Point}(&first).version;

    test::eq(assets::json_serializer{Point}(&first).version, version);
    test::ne(assets::json_serializer{Point}(&second).version, version);
    test::ne(assets::json_serializer{Point}().version, version);
}

fn void a_slice_of_plain_values_is_one_block() @test
{
    test::eq(assets::is_plain(Point), true);
    test::eq(assets::is_plain(assets::Vertex), true);
    test::eq(assets::is_plain(Leaf), false); // The gap has no value, so two bakes would not give the same file.
    test::eq(assets::is_plain(Weather), false);
    test::eq(assets::is_plain(bool[<2>]), true);
    test::eq(assets::is_plain(Weather[<2>]), false); // It does not compile as a field, because nothing checks it.
    test::eq(assets::is_plain(void*[<2>]), false);
    test::eq(assets::is_plain(assets::Handle{assets::Texture}), false);
}

// --- Private API ---

fn fault fault_of(char[] data)
{
    Tree tree;
    defer object::recursively_free{Tree}(mem, &tree);
    return @catch(assets::try_read_bytes{Tree}(mem, data, &tree));
}

<* Runs the body with a tree and its bytes. *>
macro @with_tree(; @body(Tree* tree, char[] data))
{
    Point[*] roots = { { 1, 2 }, { 3, 4 } };
    Leaf[*] leaves = { { 7, 1 }, { 8, -9 } };
    String[*] words = { "", "a\0b" };
    Weather[*] days = { SUN, RAIN };
    Branch[*] branches = { { "Twig", &roots } };
    Tree tree = {
        .name = "Fir",
        .roots = &roots,
        .leaves = &leaves,
        .words = &words,
        .raw = (assets::Json)`{ "a": 1 }`,
        .bark = { 12 },
        .moss = { { 13 }, { 14 } },
        .turn = maths::rotation(10, 20, 30),
        .place = { 1, 2, 3 },
        .days = &days,
        .weather = RAIN,
        .is_old = true,
        .height = (Metres)2.5,
        .branches = &branches,
        .sides = { false, true },
    };
    DString file;
    file.init(mem);
    defer file.free();
    assets::save_bytes{Tree}(&tree, &file);
    @body(&tree, (char[])file.str_view());
}
