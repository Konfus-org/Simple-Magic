<* Tests of the serializer: which files it reads. *>
module magic::tests::assets;
import magic;

// --- Types ---

<* An asset that needs two assets. *>
struct Pair
{
    assets::Handle{Note} a;
    assets::Handle{Note} b;
}

<* An asset that can need itself. *>
struct Ring
{
    assets::Handle{Ring} next;
}

// --- Public API ---

fn void can_read_takes_each_extension_of_the_serializer() @test
{
    assets::Serializer serializer = note_serializer();

    bool can_read = serializer.can_read("deep/a.md");

    test::eq(can_read, true);
}

fn void can_read_needs_the_dot_of_the_extension() @test
{
    assets::Serializer serializer = note_serializer();

    bool can_read = serializer.can_read("deep/atxt");

    test::eq(can_read, false);
}

fn void can_read_takes_an_extension_in_upper_case() @test
{
    assets::Serializer serializer = note_serializer();

    bool can_read = serializer.can_read("deep/A.TXT");

    test::eq(can_read, true);
}

fn void a_json_serializer_reads_the_type_as_the_extension() @test
{
    assets::Serializer serializer = assets::json_serializer{Note}();

    bool can_read = serializer.can_read("deep/a.note");

    test::eq(can_read, true);
}

fn void a_json_serializer_saves_with_the_method_of_the_type() @test
{
    DString file;
    file.init(mem);
    defer file.free();
    Note note = { .text = "hello" };

    assets::json_serializer{Note}().save(&note, &file);

    test::eq(file.str_view(), "hello");
}

fn void a_json_serializer_fills_in_the_fields() @test
{
    @with_json(`{ "text": "hello", "more": [1, 2] }`; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), "hello");
    };
}

fn void a_json_serializer_frees_what_the_fields_own() @test
{
    @with_json(`{ "text": "hello" }`; assets::Registry* registry, Machine* machine)
    {
        sz live = machine.backing.live;
        (void)assets::try_load(registry, FIRST);

        assets::unload(registry, FIRST);

        test::eq(machine.backing.live, live);
    };
}

fn void a_json_file_that_is_cut_off_leaves_no_memory() @test
{
    @with_json(`{ "text": "hello", `; assets::Registry* registry, Machine* machine)
    {
        sz live = machine.backing.live;

        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.backing.live, live);
    };
}

fn void can_read_needs_a_name_before_the_extension() @test
{
    assets::Serializer serializer = assets::serializer{Note}({ "txt", "" }, &try_load_note, &unload_note);

    test::eq(serializer.can_read("txt"), false);
    test::eq(serializer.can_read("a."), false);
    test::eq(serializer.can_read("a.txt"), true);
}

fn void a_json_asset_that_needs_an_asset_that_is_not_there_keeps_no_user() @test
{
    FakeFile[*] files = {
        FIRST_FILE,
        FIRST_META,
        { "a.pair", `{ "a": 1, "b": 5 }` },
        { "a.pair.meta", `{ "id": 9 }` },
    };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::json_serializer{Pair}());

        test::eq(@catch(assets::try_load(registry, (assets::Handle{Pair}){ 9 })), assets::NOT_LOADED);

        test::eq(text_of(registry, FIRST), "");
    };
}

fn void a_json_asset_that_needs_itself_does_not_load() @test
{
    FakeFile[*] files = { { "a.ring", `{ "next": 9 }` }, { "a.ring.meta", `{ "id": 9 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::json_serializer{Ring}());

        test::eq(@catch(assets::try_load(registry, (assets::Handle{Ring}){ 9 })), assets::NOT_LOADED);

        test::eq(machine.heard.count("'Assets/a.ring' did not load: it needs itself."), 1);
    };
}

// --- Private API ---

<* Runs the body with a registry that has a note in JSON. *>
macro @with_json(String text; @body(assets::Registry* registry, Machine* machine))
{
    FakeFile[*] files = { { "a.note", text }, { "a.note.meta", FIRST_META.text } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::json_serializer{Note}());
        @body(registry, machine);
    };
}
