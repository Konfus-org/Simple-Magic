<* Tests of the loader: which files it reads. *>
module magic::tests::assets;
import magic;

// --- Public API ---

fn void can_read_takes_each_extension_of_the_loader() @test
{
    assets::Loader loader = note_loader();

    bool can_read = loader.can_read("deep/a.md");

    test::eq(can_read, true);
}

fn void can_read_needs_the_dot_of_the_extension() @test
{
    assets::Loader loader = note_loader();

    bool can_read = loader.can_read("deep/atxt");

    test::eq(can_read, false);
}

fn void can_read_takes_an_extension_in_upper_case() @test
{
    assets::Loader loader = note_loader();

    bool can_read = loader.can_read("deep/A.TXT");

    test::eq(can_read, true);
}

fn void a_json_loader_reads_the_type_as_the_extension() @test
{
    assets::Loader loader = assets::json_loader{Note}();

    bool can_read = loader.can_read("deep/a.note");

    test::eq(can_read, true);
}

fn void a_json_loader_fills_in_the_fields() @test
{
    @with_json(`{ "text": "hello", "more": [1, 2] }`; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), "hello");
    };
}

fn void a_json_loader_frees_what_the_fields_own() @test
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
    assets::Loader loader = assets::loader{Note}({ "txt", "" }, &try_load_note, &free_note);

    test::eq(loader.can_read("txt"), false);
    test::eq(loader.can_read("a."), false);
    test::eq(loader.can_read("a.txt"), true);
}

// --- Private API ---

<* Runs the body with a registry that has a note in JSON. *>
macro @with_json(String text; @body(assets::Registry* registry, Machine* machine))
{
    FakeFile[*] files = { { "a.note", text }, { "a.note.meta", FIRST_META.text } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register(assets::json_loader{Note}());
        @body(registry, machine);
    };
}
