<* Tests of the registry: which files are assets, how the users of an asset count, and what a new serializer does. *>
module magic::tests::assets;
import magic, magic::tests::assets::other;

// --- Constants and faults ---

const FakeFile[*] ONE_NOTE = { FIRST_FILE, FIRST_META };

// The page comes first, so that the app frees it before the note that it needs.
const FakeFile[*] PAGE_AND_NOTE = { PAGE_FILE, PAGE_META, FIRST_FILE, FIRST_META };

// --- Public API ---

fn void init_registers_the_serializers_of_the_engine() @test
{
    support::@with_machine(; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        debug::Log log;
        defer log.free();
        assets::Registry registry;
        registry.init(mem, &files, &log, "");
        defer registry.free();

        test::eq(registry.serializers.items.len(), 5);
        test::@check(registry.serializers.items[0].can_read("a.model"), "no serializer reads a model");
        test::@check(registry.serializers.items[1].can_read("a.material"), "no serializer reads a material");
        test::@check(registry.serializers.items[2].can_read("a.domain"), "no serializer reads a domain");
        test::@check(registry.serializers.items[3].can_read("a.glsl"), "no serializer reads a shader");
        test::@check(registry.serializers.items[4].can_read("a.texture"), "no serializer reads a texture");
    };
}

fn void try_load_gives_the_asset_of_the_file() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void try_load_reads_a_file_one_time_for_two_users() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        (void)assets::try_load(registry, FIRST);

        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
    };
}

fn void unload_keeps_an_asset_that_has_a_user() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        (void)assets::try_load(registry, FIRST);

        assets::unload(registry, FIRST);

        // `get` loads an asset that is gone, so the test counts the reads. The search for assets makes the first one.
        (void)assets::try_get(registry, FIRST);
        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
    };
}

fn void the_last_unload_frees_the_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        sz live = machine.backing.live;
        (void)assets::try_load(registry, FIRST);

        assets::unload(registry, FIRST);

        test::eq(machine.backing.live, live);
    };
}

fn void try_get_does_not_give_an_asset_with_no_user() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_get(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void an_unload_with_no_user_is_an_error() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        assets::unload(registry, FIRST);

        test::eq(machine.heard.count("unloaded more times than it was loaded"), 1);
    };
}

fn void an_unload_with_no_user_does_not_change_the_next_load() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        assets::unload(registry, FIRST);

        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void try_load_of_an_unknown_id_says_the_id() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, SECOND);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("No asset has the id 2"), 1);
    };
}

fn void try_load_of_an_empty_handle_gives_a_fault_and_no_line() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        sz lines = machine.heard.len();

        Note*? note = assets::try_load(registry, (assets::Handle{Note}){});

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.len(), lines);
    };
}

fn void try_load_refuses_a_handle_of_a_different_type() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        Page*? page = assets::try_load(registry, (assets::Handle{Page}){ 1 });

        test::eq(@catch(page), assets::NOT_LOADED);
        test::eq(machine.heard.count("it is a 'magic.tests.assets.Note', and the handle is of a 'magic."), 1);
    };
}

fn void try_get_refuses_a_handle_of_a_different_type() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        Page*? page = assets::try_get(registry, (assets::Handle{Page}){ 1 });

        test::eq(@catch(page), assets::NOT_LOADED);
    };
}

fn void try_load_refuses_a_type_that_only_shares_the_name() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        other::Note*? note = assets::try_load(registry, (assets::Handle{other::Note}){ 1 });

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void try_load_refuses_an_extension_that_the_serializer_does_not_read() @test
{
    FakeFile[*] files = { { "first.png", "one" }, { "first.png.meta", `{ "id": 1 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("no serializer of"), 1);
    };
}

fn void try_load_says_that_a_type_has_no_serializer() @test
{
    FakeFile[*] files = { { "a.bin", "one" }, { "a.bin.meta", `{ "id": 1 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.unregister_serializer(note_serializer());

        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("no serializer of"), 1);
    };
}

fn void a_load_that_fails_adds_no_user() @test
{
    @with_assets({ { "first.txt", "" }, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        assets::unload(registry, FIRST);

        test::eq(machine.heard.count("unloaded more times than it was loaded"), 1);
    };
}

fn void a_load_that_fails_leaves_no_memory() @test
{
    @with_assets({ { "first.txt", "" }, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        sz live = machine.backing.live;

        (void)assets::try_load(registry, FIRST);

        test::eq(machine.backing.live, live);
    };
}

fn void try_load_loads_the_asset_that_an_asset_needs() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, PAGE);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void unload_frees_the_asset_that_an_asset_needed() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, PAGE);

        assets::unload(registry, PAGE);

        test::eq(text_of(registry, FIRST), "");
    };
}

fn void an_asset_that_needs_itself_does_not_load() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::serializer{Page}({ "page" }, &try_load_itself));

        Page*? page = assets::try_load(registry, PAGE);

        test::eq(@catch(page), assets::NOT_LOADED);
        test::eq(machine.heard.count("it needs itself"), 1);
    };
}

fn void the_serializer_gets_the_text_of_the_meta_file() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(meta_serializer());

        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void register_loads_an_asset_in_use_again_with_the_new_serializer() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        registry.register_serializer(meta_serializer());

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void unregister_gives_the_type_the_serializer_that_it_had() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(meta_serializer());
        (void)assets::try_load(registry, FIRST);

        registry.unregister_serializer(meta_serializer());

        test::eq(text_of(registry, FIRST), "one");
    };
}

<* The linker can give two functions with the same code one address. *>
fn void unregister_keeps_a_serializer_with_the_same_functions_and_a_different_type() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(meta_serializer());
        assets::Serializer other = meta_serializer();
        other.type = type_id(Page);

        registry.unregister_serializer(other);

        (void)assets::try_load(registry, FIRST);
        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void a_new_baker_leaves_the_assets_of_a_different_type_loaded() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        assets::try_load(registry, FIRST)!!;
        ulong before = assets::try_version(registry, FIRST)!!;

        registry.register_baker(assets::baker{Page}(fn(bake, page) {}));

        test::eq(assets::try_version(registry, FIRST)!!, before);
    };
}

fn void unregister_removes_the_serializer_with_the_same_extensions() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        assets::Serializer older = assets::serializer{Note}({ "old" }, &try_load_meta, &unload_note);
        registry.register_serializer(older);
        registry.register_serializer(meta_serializer());

        registry.unregister_serializer(older);

        (void)assets::try_load(registry, FIRST);
        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void unregister_removes_the_serializer_with_the_same_defaults() @test
{
    FakeFile[*] files = { { "a.tint", "{}" }, { "a.tint.meta", `{ "id": 9 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Tint first = { 1 };
        Tint second = { 2 };
        registry.register_serializer(assets::json_serializer{Tint}(&first));
        registry.register_serializer(assets::json_serializer{Tint}(&second));

        registry.unregister_serializer(assets::json_serializer{Tint}(&first));

        Tint*? tint = assets::try_load(registry, (assets::Handle{Tint}){ 9 });
        test::eq(tint.value ?? 0, 2);
        registry.unregister_serializer(assets::json_serializer{Tint}(&second));
    };
}

fn void unregister_of_a_serializer_that_is_not_in_use_keeps_the_assets() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(meta_serializer());
        (void)assets::try_load(registry, FIRST);

        registry.unregister_serializer(note_serializer());

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void two_types_with_one_name_each_keep_their_serializer() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::serializer{other::Note}({ "txt" }, &try_load_other));

        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void try_get_logs_one_time_that_an_asset_does_not_load_again() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        registry.unregister_serializer(note_serializer());

        (void)assets::try_get(registry, FIRST);
        (void)assets::try_get(registry, FIRST);

        test::eq(machine.heard.count("no serializer of"), 1);
    };
}

fn void a_new_serializer_lets_an_asset_that_failed_load_again() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        registry.unregister_serializer(note_serializer());
        (void)assets::try_get(registry, FIRST);

        registry.register_serializer(note_serializer());

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void a_meta_file_that_is_not_json_makes_no_asset() @test
{
    @with_assets({ FIRST_FILE, { "first.txt.meta", `{ id` } }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("is not JSON"), 1);
    };
}

fn void a_meta_file_that_is_not_an_object_makes_no_asset() @test
{
    @with_assets({ FIRST_FILE, { "first.txt.meta", `[1]` } }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("must have an"), 1);
    };
}

fn void a_meta_file_with_only_an_id_makes_an_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), "one");
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_file_refuses_a_handle_that_its_serializers_do_not_make() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        test::eq(@catch(assets::try_load(registry, (assets::Handle{Page}){ 1 })), assets::NOT_LOADED);
        test::eq(machine.heard.count("'Assets/first.txt' did not load: it is a 'magic.tests.assets.Note'"), 1);

        (void)assets::try_load(registry, FIRST); // The wrong handle does not stop the right one.

        test::eq(text_of(registry, FIRST), "one");
        test::eq(@catch(assets::try_load(registry, (assets::Handle{Page}){ 1 })), assets::NOT_LOADED);
        test::eq(machine.heard.count("'Assets/first.txt' did not load: it is a 'magic.tests.assets.Note'"), 2);
    };
}

fn void a_file_can_be_what_two_serializers_make() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::serializer{Page}({ "txt" }, &try_load_empty_page));

        test::eq(@ok(assets::try_load(registry, FIRST)), true);
        assets::unload(registry, FIRST);

        test::eq(@ok(assets::try_load(registry, (assets::Handle{Page}){ 1 })), true);
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_file_has_a_type_only_while_it_has_users() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META, { "a.tint", "one" }, { "a.tint.meta", `{ "id": 2 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        assets::try_load(registry, FIRST)!!;
        test::eq(registry.type_of_users(1), type_id(Note));
        assets::unload(registry, FIRST);
        test::eq(registry.type_of_users(1), NO_TYPE);

        test::@error(assets::try_load(registry, SECOND), assets::NOT_LOADED); // No serializer reads it.
        test::eq(registry.type_of_users(2), NO_TYPE);
    };
}

fn void a_file_that_no_serializer_reads_says_so_and_loads_when_there_is_one() @test
{
    FakeFile[*] files = { { "a.tint", "one" }, { "a.tint.meta", `{ "id": 1 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        test::eq(@catch(assets::try_load(registry, FIRST)), assets::NOT_LOADED);
        test::eq(machine.heard.count("reads its extension"), 1);

        registry.register_serializer(assets::serializer{Note}({ "tint" }, &try_load_note, &unload_note));

        test::eq(@ok(assets::try_load(registry, FIRST)), true);
    };
}

fn void a_file_that_gets_an_extension_of_a_different_type_is_an_error() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[0].name = "first.page";
        machine.files[1].name = "first.page.meta";

        registry.register("Assets/first.page");

        test::eq(text_of(registry, FIRST), "");
        test::eq(machine.heard.count("'Assets/first.page' did not load: no serializer of '"), 1);
    };
}

fn void a_meta_file_with_an_id_that_is_a_text_makes_no_asset() @test
{
    FakeFile[*] files = { FIRST_FILE, { "first.txt.meta", `{ "id": "1" }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("must have an"), 1);
    };
}

fn void a_meta_file_with_a_negative_id_makes_no_asset() @test
{
    FakeFile[*] files = { FIRST_FILE, { "first.txt.meta", `{ "id": -1 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("must have an"), 1);
    };
}

fn void a_meta_file_with_no_file_beside_it_makes_no_asset() @test
{
    @with_assets({ { "first.txt.meta", `{ "id": 1 }` } }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("has no asset file beside it"), 1);
    };
}

fn void a_file_with_no_meta_file_is_no_asset() @test
{
    @with_assets({ FIRST_FILE }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = assets::try_load(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void the_first_of_two_files_with_one_id_is_the_asset() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META, { "b.txt", "two" }, { "b.txt.meta", `{ "id": 1 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        test::eq(text_of(registry, FIRST), "one");
        test::eq(machine.heard.count("has the id 1 too"), 1);
    };
}

fn void free_frees_each_asset_that_has_a_user() @test
{
    Machine machine;
    machine.init(files: PAGE_AND_NOTE[..]);
    defer machine.free();
    app::Application app;
    app.open(support::NO_OPTIONS, machine.config());
    app.assets.register_serializer(note_serializer());
    app.assets.register_serializer(page_serializer());
    (void)assets::try_load(&app.assets, PAGE);

    app.close();

    test::eq(machine.backing.live, 0);
}

fn void try_load_refuses_a_type_that_only_shares_the_name_of_a_loaded_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        other::Note*? note = assets::try_load(registry, (assets::Handle{other::Note}){ 1 });

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void try_get_refuses_a_type_that_only_shares_the_name_of_a_loaded_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        other::Note*? note = assets::try_get(registry, (assets::Handle{other::Note}){ 1 });

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void a_try_get_with_the_wrong_type_does_not_stop_the_right_one() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        registry.register_serializer(meta_serializer());

        (void)assets::try_get(registry, (assets::Handle{other::Note}){ 1 });

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void unload_refuses_a_handle_of_a_different_type() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        Note* note = assets::try_get(registry, FIRST) ?? null;

        assets::unload(registry, (assets::Handle{Page}){ 1 });

        Note* after = assets::try_get(registry, FIRST) ?? null;
        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
        test::eq((uptr)after, (uptr)note);
        test::eq(machine.heard.count("'Assets/first.txt' keeps its user: it is a 'magic.tests.assets.Note'"), 1);
    };
}

fn void an_asset_loads_again_when_the_serializer_of_what_it_needs_comes_back() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, PAGE);
        registry.unregister_serializer(note_serializer());
        registry.register_serializer(page_serializer());
        (void)assets::try_get(registry, PAGE);

        registry.register_serializer(note_serializer());

        Page*? page = assets::try_get(registry, PAGE);
        test::eq(@ok(page), true);
    };
}

fn void an_unload_function_cannot_load_an_asset() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(
            assets::serializer{Page}({ "page" }, &try_load_empty_page, &unload_page_with_a_load)
        );
        (void)assets::try_load(registry, PAGE);

        assets::unload(registry, PAGE);

        test::eq(machine.heard.count("a serializer frees an asset"), 1);
        test::eq(text_of(registry, FIRST), "");
    };
}

fn void register_refuses_a_serializer_during_a_load() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::serializer{Page}({ "page" }, &try_load_page_and_register));

        (void)assets::try_load(registry, PAGE);

        test::eq(machine.heard.count("during a load"), 1);
    };
}

fn void unload_refuses_a_type_that_only_shares_the_name_when_there_is_no_serializer() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        registry.unregister_serializer(note_serializer());

        assets::unload(registry, (assets::Handle{other::Note}){ 1 });

        registry.register_serializer(note_serializer());
        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void unload_works_when_a_type_that_shares_the_name_took_the_serializer() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        registry.unregister_serializer(note_serializer());
        registry.register_serializer(assets::serializer{other::Note}({ "txt" }, &try_load_other));

        assets::unload(registry, FIRST);

        other::Note*? note = assets::try_load(registry, (assets::Handle{other::Note}){ 1 });
        test::eq(@ok(note), true);
    };
}

fn void try_get_does_not_give_what_the_serializer_of_a_type_that_shares_the_name_makes() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        registry.unregister_serializer(note_serializer());
        registry.register_serializer(assets::serializer{other::Note}({ "txt" }, &try_load_other));

        Note*? note = assets::try_get(registry, FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void a_serializer_with_the_type_id_of_a_different_type_is_not_registered() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        assets::Serializer serializer = assets::serializer{Page}({ "page" }, &try_load_page, &unload_page);
        serializer.type = type_id(Note);

        test::eq(registry.register_serializer(serializer), false);

        test::eq(machine.heard.count("is not registered: 'magic.tests.assets.Note' has its type id."), 1);
    };
}

fn void a_serializer_of_a_different_type_leaves_the_asset_loaded() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        assets::try_load(registry, FIRST)!!;
        ulong before = assets::try_version(registry, FIRST)!!;

        registry.register_serializer(assets::serializer{Page}({ "txt" }, &try_load_page, &unload_page));

        assets::try_get(registry, FIRST)!!;
        test::eq(assets::try_version(registry, FIRST)!!, before);
    };
}

fn void a_serializer_for_a_different_extension_leaves_the_asset_loaded() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        registry.register_serializer(assets::serializer{Note}({ "png" }, &try_load_meta, &unload_note));

        test::eq(text_of(registry, FIRST), "one");
        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
    };
}

fn void a_changed_file_loads_its_asset_again() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[0].text = "two";

        registry.reload("Assets/first.txt");

        test::eq(text_of(registry, FIRST), "two");
        test::eq(machine.heard.count("Asset file 'Assets/first.txt' changed."), 1);
    };
}

fn void a_changed_meta_file_loads_its_asset_again() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(meta_serializer());
        (void)assets::try_load(registry, FIRST);
        machine.files[1].text = `{ "id": 1, "size": 4 }`;

        registry.reload("Assets/first.txt.meta");

        test::eq(text_of(registry, FIRST), `{ "id": 1, "size": 4 }`);
    };
}

fn void a_changed_file_that_is_broken_keeps_the_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[0].text = "";

        registry.reload("Assets/first.txt");

        test::eq(text_of(registry, FIRST), "one");
        test::eq(machine.heard.count("'Assets/first.txt' did not load"), 1);
    };
}

fn void a_changed_file_with_no_user_does_not_load() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        registry.reload("Assets/first.txt");

        // Each read is of the meta file: one at the start, and one for its id now.
        test::eq(machine.calls.count("try_read_file"), 2);
        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
        test::eq(text_of(registry, FIRST), "");
    };
}

fn void a_changed_file_that_failed_loads_for_its_next_user() @test
{
    @with_assets({ { "first.txt", "" }, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        test::eq(@catch(assets::try_load(registry, FIRST)), assets::NOT_LOADED);
        machine.files[0].text = "two";

        registry.reload("Assets/first.txt");

        test::eq((assets::try_load(registry, FIRST) ?? &&(Note){}).text, "two");
    };
}

fn void a_new_file_with_a_meta_file_is_a_new_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        machine.files[2] = { "second.txt", "new" };
        registry.reload("Assets/second.txt"); // Its meta file is not there yet.
        machine.files[3] = { "second.txt.meta", `{ "id": 2 }` };

        registry.reload("Assets/second.txt.meta");

        test::eq((assets::try_load(registry, SECOND) ?? &&(Note){}).text, "new");
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_meta_file_with_a_new_id_is_a_different_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[1].text = `{ "id": 2 }`;

        registry.reload("Assets/first.txt.meta");

        test::eq(@catch(assets::try_get(registry, FIRST)), assets::NOT_LOADED);
        test::eq((assets::try_load(registry, SECOND) ?? &&(Note){}).text, "one");
    };
}

fn void a_file_that_is_gone_frees_its_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.file_stamps[0] = 0;

        registry.unregister("Assets/first.txt");

        test::eq(text_of(registry, FIRST), "");
        test::eq(@catch(assets::try_load(registry, FIRST)), assets::NOT_LOADED);
        test::eq(machine.heard.count("The file of the asset 1 is gone."), 1);
    };
}

fn void a_meta_file_that_is_gone_frees_its_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.file_stamps[1] = 0;

        registry.unregister("Assets/first.txt.meta");

        test::eq(text_of(registry, FIRST), "");
    };
}

fn void a_file_that_comes_back_gives_its_users_the_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.file_stamps[0] = 0;
        registry.unregister("Assets/first.txt");
        machine.file_stamps[0] = 2;
        machine.files[0].text = "back";

        registry.register("Assets/first.txt");

        test::eq(text_of(registry, FIRST), "back");
        assets::unload(registry, FIRST);
        test::eq(text_of(registry, FIRST), "");
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_file_with_a_new_name_keeps_its_users() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[0].name = "other.md";
        machine.files[1].name = "other.md.meta";

        registry.register("Assets/other.md"); // The new name can come before the old one goes.
        registry.unregister("Assets/first.txt");
        machine.files[0].text = "two";
        registry.reload("Assets/other.md");

        test::eq(text_of(registry, FIRST), "two");
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_copy_of_an_asset_with_the_same_id_is_an_error() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[2] = { "copy.txt", "copy" };
        machine.files[3] = { "copy.txt.meta", FIRST_META.text };

        registry.register("Assets/copy.txt");

        test::eq(machine.heard.count("'Assets/first.txt' has the id 1 too"), 1);
        test::eq(machine.heard.count("Found the asset"), 0);
        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void each_change_of_a_file_fires_an_event() @test
{
    support::@with_app(files: { FIRST_FILE, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        (void)assets::try_load(&app.assets, FIRST);
        Changes changes = { .assets = &app.assets };
        app.events.register(&changes, &Changes.on_asset);

        machine.files[0].text = "two";
        app.assets.reload("Assets/first.txt");
        test::eq(changes.count, 1);
        test::eq(changes.last.id, 1UL);
        test::eq(changes.last.change, platform::FileChange.CHANGED);
        test::eq(changes.text, "two"); // The listener can use the new asset.

        machine.file_stamps[0] = 0;
        app.assets.unregister("Assets/first.txt");
        test::eq(changes.count, 2);
        test::eq(changes.last.id, 1UL);
        test::eq(changes.last.change, platform::FileChange.REMOVED);

        machine.file_stamps[0] = 3;
        app.assets.register("Assets/first.txt");
        test::eq(changes.count, 3);
        test::eq(changes.last.id, 1UL);
        test::eq(changes.last.change, platform::FileChange.ADDED);
    };
}

fn void a_file_that_does_not_load_fires_no_event() @test
{
    support::@with_app(files: { FIRST_FILE, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        (void)assets::try_load(&app.assets, FIRST);
        Changes changes = { .assets = &app.assets };
        app.events.register(&changes, &Changes.on_asset);
        machine.files[0].text = "";

        app.assets.reload("Assets/first.txt");

        test::eq(changes.count, 0);
        test::eq(machine.heard.count("'Assets/first.txt' did not load"), 1);
    };
}

fn void a_meta_file_that_moves_to_a_new_file_keeps_the_users() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[1].name = "other.md.meta";
        machine.files[2] = { "other.md", "two" };

        settle(app, machine, 300);

        test::eq(text_of(&app.assets, FIRST), "two");
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_file_with_a_new_name_goes_and_is_added_one_time() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[0].name = "other.md";
        machine.files[1].name = "other.md.meta";

        settle(app, machine, 300);

        test::eq(text_of(&app.assets, FIRST), "one");
        test::eq(machine.calls.count("try_read_file Assets/other.md.meta"), 2); // For the id and for the serializer.
        test::eq(changes.count, 2);
        test::eq(changes.first, platform::FileChange.REMOVED);
        test::eq(changes.last.change, platform::FileChange.ADDED);
    };
}

fn void a_copy_is_the_asset_when_it_is_saved_after_the_first_file_goes() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[2] = { "other.md", "two" };
        machine.files[3] = { "other.md.meta", FIRST_META.text };
        settle(app, machine, 300);
        test::eq(text_of(&app.assets, FIRST), "one");
        test::eq(machine.heard.count("has the id 1 too"), 2); // For the file, and for its meta file.
        machine.file_stamps[0] = 0;
        machine.file_stamps[1] = 0;

        settle(app, machine, 2000);

        test::eq(text_of(&app.assets, FIRST), "");
        machine.file_stamps[2] = 9;
        settle(app, machine, 4000);

        test::eq(text_of(&app.assets, FIRST), "two");
        test::eq(machine.heard.count("has the id 1 too"), 2);
    };
}

fn void two_meta_files_can_swap_their_ids() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[2] = { "b.txt", "two" };
        machine.files[3] = { "b.txt.meta", `{ "id": 2 }` };
        settle(app, machine, 300);
        (void)assets::try_load(&app.assets, SECOND);
        machine.files[1].text = `{ "id": 2 }`;
        machine.files[3].text = `{ "id": 1 }`;
        machine.file_stamps[1] = 5;
        machine.file_stamps[3] = 5;

        settle(app, machine, 2000);

        test::eq(text_of(&app.assets, FIRST), "two");
        test::eq(text_of(&app.assets, SECOND), "one");
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_name_that_changes_only_its_letter_case_keeps_the_users() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        app.files.api.has_file = &has_file_in_any_case;
        machine.files[0].name = "First.txt";
        machine.files[1].name = "First.txt.meta";
        settle(app, machine, 300);
        machine.files[0].text = "two";
        machine.file_stamps[0] = 9;

        settle(app, machine, 2000);

        test::eq(text_of(&app.assets, FIRST), "two");
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_new_asset_fires_one_event() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[2] = { "b.txt", "two" };
        machine.files[3] = { "b.txt.meta", `{ "id": 2 }` };

        settle(app, machine, 300);

        test::eq(changes.count, 1);
        test::eq(changes.last.id, 2UL);
        test::eq(changes.last.change, platform::FileChange.ADDED);
    };
}

fn void a_file_with_a_new_name_that_does_not_load_is_not_added() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[0] = { "other.md", "" };
        machine.files[1].name = "other.md.meta";

        settle(app, machine, 300);
        test::eq(changes.count, 1);
        test::eq(changes.last.change, platform::FileChange.REMOVED);
        machine.files[0].text = "two";
        machine.file_stamps[0] = 5;
        settle(app, machine, 2000);

        test::eq(text_of(&app.assets, FIRST), "two");
        test::eq(changes.count, 2);
        test::eq(changes.last.change, platform::FileChange.CHANGED);
    };
}

fn void a_meta_file_that_breaks_keeps_the_asset() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[1].text = "{";
        machine.file_stamps[1] = 5;

        settle(app, machine, 300);

        test::eq(text_of(&app.assets, FIRST), "one");
        test::eq(changes.count, 0);
        test::eq(machine.heard.count("is not JSON"), 1);
    };
}

fn void the_log_says_one_time_that_a_file_is_gone() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.file_stamps[0] = 0;
        settle(app, machine, 300);

        for (int i; i < 5; i++) (void)assets::try_load(&app.assets, FIRST);

        test::eq(machine.heard.count("The file of the asset 1 is gone."), 1);
        test::eq(machine.heard.problems, 0);
    };
}

fn void load_of_an_asset_whose_file_is_gone_gets_it_when_the_file_comes_back() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        assets::unload(&app.assets, FIRST);
        machine.file_stamps[0] = 0;
        settle(app, machine, 300);
        NoteUser user = { .note = FIRST };

        uint failures = assets::load(&app.assets, &user);

        test::eq(failures, 0U);
        test::eq(user.note.id, FIRST.id);
        machine.file_stamps[0] = 5;
        settle(app, machine, 2000);

        test::eq(text_of(&app.assets, FIRST), "one");
        test::eq(machine.heard.problems, 0);
    };
}

fn void is_asset_says_if_a_handle_can_load() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        NoteUser unknown = { .note = { 99 } };
        assets::load(registry, &unknown);
        machine.heard.problems = 0;

        test::eq(assets::is_asset(registry, FIRST), true);
        test::eq(assets::is_asset(registry, (assets::Handle{Page}){ 1 }), false);
        test::eq(assets::is_asset(registry, unknown.note), false);
        test::eq(assets::is_asset(registry, (assets::Handle{Note}){}), false);
        test::eq(machine.heard.problems, 0);
    };
}

fn void an_asset_has_the_name_of_its_file_while_that_is_there() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        test::eq(registry.try_name_of(1) ?? "none", "first.txt");
        test::@error(registry.try_name_of(99), assets::NOT_LOADED);
        (void)assets::try_load(registry, FIRST);

        registry.unregister("Assets/first.txt");

        test::@error(registry.try_name_of(1), assets::NOT_LOADED);
    };
}

fn void a_handle_that_failed_takes_no_user_from_a_later_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        NoteUser user = { .note = { 99 } };
        test::eq(assets::load(registry, &user), 1U);
        test::eq(user.note.has_failed(), true);
        test::eq(user.note.asset_id(), 99UL);
        test::@error(assets::try_load(registry, user.note), assets::NOT_LOADED);
        test::eq(machine.heard.count("No asset has the id"), 1);
        machine.files[0] = { "later.txt", "later" };
        machine.files[1] = { "later.txt.meta", `{ "id": 99 }` };
        registry.register("Assets/later.txt");
        test::eq(@ok(assets::try_load(registry, (assets::Handle{Note}){ 99 })), true);

        assets::unload(registry, &user);

        test::eq(text_of(registry, { 99 }), "later");
        test::eq(assets::load(registry, &user), 0U);
        test::eq(user.note.has_failed(), false);
        test::eq(user.note.id, 99UL);
    };
}

fn void load_counts_each_handle_of_a_list_that_failed() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note}[3] notes = { { 98 }, { 99 }, FIRST }; // The last one loads.

        test::eq(assets::load(registry, &notes), 2U);

        assets::unload(registry, &notes);
    };
}

fn void a_broken_file_that_goes_is_in_the_log() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[0] = { "other.md", "" };
        machine.files[1].name = "other.md.meta";
        settle(app, machine, 300);
        machine.file_stamps[0] = 0;

        settle(app, machine, 2000);

        // One for the old name, and one for the new one.
        test::eq(machine.heard.count("The file of the asset 1 is gone."), 2);
    };
}

fn void the_meta_file_of_a_copy_that_breaks_is_in_the_log_one_time() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        machine.files[2] = { "other.md", "two" };
        machine.files[3] = { "other.md.meta", FIRST_META.text };
        settle(app, machine, 300);
        machine.files[3].text = "{";
        machine.file_stamps[3] = 7;

        settle(app, machine, 2000);

        test::eq(machine.heard.count("'Assets/other.md.meta' is not JSON"), 1);
    };
}

fn void a_file_that_changes_before_its_next_use_is_no_new_asset() @test
{
    @with_frames(; app::Application* app, Machine* machine, Changes* changes)
    {
        app.assets.register_serializer(note_serializer()); // Frees the asset until its next use.
        machine.files[0].text = "two";
        machine.file_stamps[0] = 5;

        settle(app, machine, 300);

        test::eq(text_of(&app.assets, FIRST), "two");
        test::eq(changes.count, 1);
        test::eq(changes.last.change, platform::FileChange.CHANGED);
    };
}

fn void two_files_whose_names_differ_in_letter_case_are_two_files() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[2] = { "First.txt", "two" };
        machine.files[3] = { "First.txt.meta", FIRST_META.text };
        machine.file_stamps[2] = 9;

        registry.register("Assets/First.txt");

        test::eq(text_of(registry, FIRST), "one");
        test::eq(machine.heard.count("has the id 1 too"), 1);
    };
}

fn void the_app_loads_a_changed_asset_again() @test
{
    support::@with_app(files: { FIRST_FILE, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        (void)assets::try_load(&app.assets, FIRST);
        machine.running = true;
        support::frame_at(app, machine, 1);
        machine.files[0].text = "two";
        machine.file_stamps[0] = 2;

        support::frame_at(app, machine, 300);
        test::eq(text_of(&app.assets, FIRST), "one");
        support::frame_at(app, machine, 600);

        test::eq(text_of(&app.assets, FIRST), "two");
    };
}

fn void a_file_that_does_not_read_is_an_error() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        machine.file_stamps[0] = 0;

        test::eq(@catch(assets::try_load(registry, FIRST)), assets::NOT_LOADED);

        test::eq(machine.heard.count("did not load: the file or its meta file did not read"), 1);
    };
}

fn void register_of_one_of_two_files_waits_for_the_other_one() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        machine.files[2] = { "second.txt", "new" };

        registry.register("Assets/second.txt");
        test::eq(@catch(assets::try_load(registry, SECOND)), assets::NOT_LOADED);
        machine.files[3] = { "second.txt.meta", `{ "id": 2 }` };
        registry.register("Assets/second.txt.meta");

        test::eq((assets::try_load(registry, SECOND) ?? &&(Note){}).text, "new");
    };
}

fn void unregister_of_a_file_that_is_no_asset_does_nothing() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);

        registry.unregister("Assets/other.txt");

        test::eq(text_of(registry, FIRST), "one");
        test::eq(machine.heard.count("is gone"), 0);
    };
}

fn void a_move_to_a_different_folder_fires_two_events() @test
{
    support::@with_app(files: { FIRST_FILE, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        (void)assets::try_load(&app.assets, FIRST);
        Changes changes = { .assets = &app.assets };
        app.events.register(&changes, &Changes.on_asset);
        machine.files[0].name = "a/first.txt";
        machine.files[1].name = "a/first.txt.meta";

        app.assets.register("Assets/a/first.txt"); // The watcher can look at the new folder first.
        app.assets.unregister("Assets/first.txt");

        test::eq(text_of(&app.assets, FIRST), "one");
        test::eq(changes.count, 2);
        test::eq(changes.first, platform::FileChange.REMOVED);
        test::eq(changes.last.change, platform::FileChange.ADDED);
    };
}

fn void a_listener_can_register_the_asset_that_moves() @test
{
    support::@with_app(files: { FIRST_FILE, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        (void)assets::try_load(&app.assets, FIRST);
        Changes changes = { .assets = &app.assets };
        app.events.register(&changes, &Changes.on_asset);
        app.events.register(&app.assets, &register_moved_note);
        machine.files[0].name = "a/first.txt";
        machine.files[1].name = "a/first.txt.meta";

        app.assets.register("Assets/a/first.txt");

        test::eq(text_of(&app.assets, FIRST), "one");
        test::eq(changes.count, 2); // REMOVED, and one ADDED.
    };
}

fn void a_move_of_a_broken_file_fires_that_the_asset_goes() @test
{
    support::@with_app(files: { FIRST_FILE, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        (void)assets::try_load(&app.assets, FIRST);
        Changes changes = { .assets = &app.assets };
        app.events.register(&changes, &Changes.on_asset);
        machine.files[0] = { "a/first.txt", "" };
        machine.files[1].name = "a/first.txt.meta";

        app.assets.register("Assets/a/first.txt");

        test::eq(changes.count, 1);
        test::eq(changes.last.change, platform::FileChange.REMOVED);
    };
}

fn void a_new_asset_lets_one_that_needs_it_load() @test
{
    @with_assets({ PAGE_FILE, PAGE_META }; assets::Registry* registry, Machine* machine)
    {
        test::eq(@catch(assets::try_load(registry, PAGE)), assets::NOT_LOADED);
        machine.files[2] = FIRST_FILE;
        machine.files[3] = FIRST_META;

        registry.register("Assets/first.txt");

        test::eq(@ok(assets::try_load(registry, PAGE)), true);
    };
}

fn void a_file_that_never_loaded_fires_no_event_when_it_stays_broken() @test
{
    support::@with_app(files: { { "first.txt", "" }, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        NoteUser user = { .note = FIRST };
        assets::load(&app.assets, &user);
        Changes changes = { .assets = &app.assets };
        app.events.register(&changes, &Changes.on_asset);

        app.assets.reload("Assets/first.txt");

        test::eq(changes.count, 0);
    };
}

fn void an_error_about_an_asset_whose_file_is_gone_has_its_id() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        registry.unregister("Assets/first.txt");

        (void)assets::try_load(registry, (assets::Handle{Page}){ 1 });

        test::eq(machine.heard.count("'asset 1' did not load: it is a"), 1);
    };
}

fn void unload_of_ids_with_no_user_is_an_error() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        ulong[] ids = { FIRST.id };

        assets::unload(registry, ids);

        test::eq(machine.heard.count("more times than"), 1);
    };
}

fn void register_serializer_refuses_a_serializer_during_a_free() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(
            assets::serializer{Page}({ "page" }, &try_load_empty_page, &unload_page_and_register)
        );
        (void)assets::try_load(registry, PAGE);

        assets::unload(registry, PAGE);

        test::eq(machine.heard.count("during a load or a free"), 1);
    };
}

fn void init_looks_for_assets_in_each_folder_below_and_only_at_meta_files() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META, { "a.metal", "" } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        test::eq(machine.calls.count("read_dir Assets and below"), 1);
        test::eq(machine.heard.problems, 0); // A name that only has `.meta` in it is no meta file.
    };
}

fn void unregister_lets_an_asset_that_failed_load_again() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        assets::Serializer broken = assets::serializer{Note}({ "txt" }, &refuse_note);
        registry.register_serializer(broken);
        test::eq(@catch(assets::try_load(registry, FIRST)), assets::NOT_LOADED);

        registry.unregister_serializer(broken);

        test::eq((assets::try_load(registry, FIRST) ?? &&(Note){}).text, "one");
    };
}

fn void a_new_file_whose_meta_file_does_not_read_is_no_asset() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        machine.files[2] = { "b.txt", "two" };
        machine.files[3] = { "b.txt.meta", "{" };

        registry.register("Assets/b.txt.meta");

        test::eq(machine.heard.count("'Assets/b.txt.meta' is not JSON"), 1);
        test::eq(machine.heard.count("Found the asset"), 0);
    };
}

fn void a_file_with_a_new_name_can_have_a_new_type() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        machine.files[0].name = "a.page";
        machine.files[1] = { "a.page.meta", `{ "id": 1 }` };

        registry.register("Assets/a.page");

        test::eq(machine.heard.count("Found the asset 'Assets/a.page'"), 1);
        test::eq(@catch(assets::try_load(registry, FIRST)), assets::NOT_LOADED);
        test::eq(machine.heard.count("it is a 'magic.tests.assets.Page', and the handle is of a"), 1);
    };
}

// --- Private API ---

<* A listener that keeps the last change of an asset. *>
struct Changes
{
    assets::Registry* assets; // Not owned.
    platform::FileChange first;
    events::AssetChange last;
    String text; // Of `FIRST` at the last change. Not owned.
    int count;
}

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Changes.on_asset(&self, void* sender, events::AssetChange* evt)
{
    if (!self.count) self.first = evt.change;
    self.last = *evt;
    self.text = text_of(self.assets, FIRST);
    self.count++;
    return false;
}

<*
 @param [&in] source
 @param [&inout] note
*>
fn void? refuse_note(assets::Source* source, Note* note) => NOT_FOUND~;

<* Runs the body with an app that runs frames and has a user of `FIRST`. `changes` has the events of the assets. *>
macro @with_frames(; @body(app::Application* app, Machine* machine, Changes* changes))
{
    support::@with_app(files: { FIRST_FILE, FIRST_META }; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(note_serializer());
        (void)assets::try_load(&app.assets, FIRST);
        machine.running = true;
        Changes changes = { .assets = &app.assets };
        app.events.register(&changes, &Changes.on_asset);
        support::frame_at(app, machine, 1);
        @body(app, machine, &changes);
    };
}

<*
 Runs frames until each file that changed has settled.

 @param [&inout] app
 @param [&inout] machine
*>
fn void settle(app::Application* app, Machine* machine, chrono::Millis from)
{
    support::frame_at(app, machine, from);
    support::frame_at(app, machine, from + 300);
    support::frame_at(app, machine, from + 600);
}

<*
 Finds a file as a disk of Windows does.

 @param [&in] files
*>
fn bool has_file_in_any_case(platform::FileSystem* files, String path)
{
    Machine* machine = files.backend;
    foreach (i, file : machine.files)
    {
        if (!file.name.len || !machine.file_stamps[i]) continue;
        if (path.ends_with("/") || path.len != support::ASSET_FOLDER.len + 1 + file.name.len) continue;
        if (!path[support::ASSET_FOLDER.len + 1..].compare_to_ignore_case(file.name)) return true;
    }
    return false;
}

struct NoteUser
{
    assets::Handle{Note} note;
}

<*
 Breaks the rule that a serializer registers no serializer.

 @param [&inout] registry
 @param [&inout] page
*>
fn void unload_page_and_register(assets::Registry* registry, Page* page)
{
    registry.register_serializer(page_serializer());
}

<*
 @param [&inout] registry
 @param [in] sender
 @param [&in] evt
*>
fn bool register_moved_note(assets::Registry* registry, void* sender, events::AssetChange* evt)
{
    if (evt.change == REMOVED) registry.register("Assets/a/first.txt");
    return false;
}
