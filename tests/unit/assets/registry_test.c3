<* Tests of the registry: which files are assets, how the users of an asset count, and what a new loader does. *>
module magic::tests::assets;
import magic, magic::tests::assets::other;

const FakeFile[*] ONE_NOTE = { FIRST_FILE, FIRST_META };

// The page comes first, so that the app frees it before the note that it needs.
const FakeFile[*] PAGE_AND_NOTE = { PAGE_FILE, PAGE_META, FIRST_FILE, FIRST_META };

fn void load_gives_the_asset_of_the_file() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void load_reads_a_file_one_time_for_two_users() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        (void)registry.load(FIRST);

        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
    };
}

fn void release_keeps_an_asset_that_has_a_user() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        (void)registry.load(FIRST);

        registry.release(FIRST);

        // `get` loads an asset that is gone, so the test counts the reads. The search for assets makes the first one.
        (void)registry.get(FIRST);
        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
    };
}

fn void the_last_release_frees_the_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        sz live = machine.backing.live;
        (void)registry.load(FIRST);

        registry.release(FIRST);

        test::eq(machine.backing.live, live);
    };
}

fn void get_does_not_give_an_asset_with_no_user() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.get(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void a_release_with_no_user_is_an_error() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.release(FIRST);

        test::eq(machine.heard.count("released more times than it was loaded"), 1);
    };
}

fn void a_release_with_no_user_does_not_change_the_next_load() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.release(FIRST);

        (void)registry.load(FIRST);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void load_of_an_unknown_id_says_the_id() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(SECOND);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("No asset has the id 2"), 1);
    };
}

fn void load_of_an_empty_handle_gives_a_fault_and_no_line() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        sz lines = machine.heard.len();

        Note*? note = registry.load((assets::Handle{Note}){});

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.len(), lines);
    };
}

fn void load_refuses_a_handle_of_a_different_type() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        Page*? page = registry.load((assets::Handle{Page}){ 1 });

        test::eq(@catch(page), assets::NOT_LOADED);
        test::eq(machine.heard.count("it is a 'Note', and the handle is of a 'magic.tests.assets.Page'"), 1);
    };
}

fn void get_refuses_a_handle_of_a_different_type() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);

        Page*? page = registry.get((assets::Handle{Page}){ 1 });

        test::eq(@catch(page), assets::NOT_LOADED);
    };
}

fn void load_refuses_a_type_that_only_shares_the_name() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        other::Note*? note = registry.load((assets::Handle{other::Note}){ 1 });

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void load_refuses_an_extension_that_the_loader_does_not_read() @test
{
    FakeFile[*] files = { { "first.png", "one" }, { "first.png.meta", `{ "id": 1, "type": "Note" }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("does not read its extension"), 1);
    };
}

fn void load_says_that_a_type_has_no_loader() @test
{
    FakeFile[*] files = { { "a.bin", "one" }, { "a.bin.meta", `{ "id": 1, "type": "Note" }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.unregister(note_loader());

        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("has no loader"), 1);
    };
}

fn void a_load_that_fails_adds_no_user() @test
{
    @with_assets({ { "first.txt", "" }, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);

        registry.release(FIRST);

        test::eq(machine.heard.count("released more times than it was loaded"), 1);
    };
}

fn void a_load_that_fails_leaves_no_memory() @test
{
    @with_assets({ { "first.txt", "" }, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        sz live = machine.backing.live;

        (void)registry.load(FIRST);

        test::eq(machine.backing.live, live);
    };
}

fn void load_loads_the_asset_that_an_asset_needs() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(PAGE);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void release_frees_the_asset_that_an_asset_needed() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(PAGE);

        registry.release(PAGE);

        test::eq(text_of(registry, FIRST), "");
    };
}

fn void an_asset_that_needs_itself_does_not_load() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register(assets::loader{Page}({ "page" }, &load_itself));

        Page*? page = registry.load(PAGE);

        test::eq(@catch(page), assets::NOT_LOADED);
        test::eq(machine.heard.count("it needs itself"), 1);
    };
}

fn void the_loader_gets_the_settings_of_the_sidecar() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register(settings_loader());

        (void)registry.load(FIRST);

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void register_loads_an_asset_in_use_again_with_the_new_loader() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);

        registry.register(settings_loader());

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void unregister_gives_the_type_the_loader_that_it_had() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register(settings_loader());
        (void)registry.load(FIRST);

        registry.unregister(settings_loader());

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void unregister_of_a_loader_that_is_not_in_use_keeps_the_assets() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register(settings_loader());
        (void)registry.load(FIRST);

        registry.unregister(note_loader());

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void register_refuses_a_different_type_with_the_same_name() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        bool registered = registry.register(assets::loader{other::Note}({ "txt" }, &load_other));

        test::eq(registered, false);
    };
}

fn void get_logs_one_time_that_an_asset_does_not_load_again() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        registry.unregister(note_loader());

        (void)registry.get(FIRST);
        (void)registry.get(FIRST);

        test::eq(machine.heard.count("has no loader"), 1);
    };
}

fn void a_new_loader_lets_an_asset_that_failed_load_again() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        registry.unregister(note_loader());
        (void)registry.get(FIRST);

        registry.register(note_loader());

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void a_sidecar_that_is_not_json_makes_no_asset() @test
{
    @with_assets({ FIRST_FILE, { "first.txt.meta", `{ id` } }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("is not JSON"), 1);
    };
}

fn void a_sidecar_that_is_not_an_object_makes_no_asset() @test
{
    @with_assets({ FIRST_FILE, { "first.txt.meta", `[1]` } }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("must have an"), 1);
    };
}

fn void a_sidecar_with_no_type_makes_no_asset() @test
{
    @with_assets({ FIRST_FILE, { "first.txt.meta", `{ "id": 1 }` } }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("must have an"), 1);
    };
}

fn void a_sidecar_with_an_id_that_is_a_text_makes_no_asset() @test
{
    FakeFile[*] files = { FIRST_FILE, { "first.txt.meta", `{ "id": "1", "type": "Note" }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("must have an"), 1);
    };
}

fn void a_sidecar_with_a_negative_id_makes_no_asset() @test
{
    FakeFile[*] files = { FIRST_FILE, { "first.txt.meta", `{ "id": -1, "type": "Note" }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("must have an"), 1);
    };
}

fn void a_sidecar_with_no_file_beside_it_makes_no_asset() @test
{
    @with_assets({ { "first.txt.meta", `{ "id": 1, "type": "Note" }` } }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
        test::eq(machine.heard.count("has no asset file beside it"), 1);
    };
}

fn void a_file_with_no_sidecar_is_no_asset() @test
{
    @with_assets({ FIRST_FILE }; assets::Registry* registry, Machine* machine)
    {
        Note*? note = registry.load(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void the_first_of_two_files_with_one_id_is_the_asset() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META, { "b.txt", "two" }, { "b.txt.meta", `{ "id": 1, "type": "Note" }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);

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
    app.assets.register(note_loader());
    app.assets.register(page_loader());
    (void)app.assets.load(PAGE);

    app.close();

    test::eq(machine.backing.live, 0);
}

fn void load_refuses_a_type_that_only_shares_the_name_of_a_loaded_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);

        other::Note*? note = registry.load((assets::Handle{other::Note}){ 1 });

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void get_refuses_a_type_that_only_shares_the_name_of_a_loaded_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);

        other::Note*? note = registry.get((assets::Handle{other::Note}){ 1 });

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}

fn void a_get_with_the_wrong_type_does_not_stop_the_right_one() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        registry.register(settings_loader());

        (void)registry.get((assets::Handle{other::Note}){ 1 });

        test::eq(text_of(registry, FIRST), FIRST_META.text);
    };
}

fn void release_refuses_a_handle_of_a_different_type() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        Note* note = registry.get(FIRST) ?? null;

        registry.release((assets::Handle{Page}){ 1 });

        Note* after = registry.get(FIRST) ?? null;
        test::eq(machine.calls.count("try_read_file Assets/first.txt.meta"), 2);
        test::eq((uptr)after, (uptr)note);
    };
}

fn void an_asset_loads_again_when_the_loader_of_what_it_needs_comes_back() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(PAGE);
        registry.unregister(note_loader());
        registry.register(page_loader());
        (void)registry.get(PAGE);

        registry.register(note_loader());

        Page*? page = registry.get(PAGE);
        test::eq(@ok(page), true);
    };
}

fn void a_free_function_cannot_load_an_asset() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register(assets::loader{Page}({ "page" }, &load_empty_page, &free_page_with_a_load));
        (void)registry.load(PAGE);

        registry.release(PAGE);

        test::eq(machine.heard.count("a loader frees an asset"), 1);
        test::eq(text_of(registry, FIRST), "");
    };
}

fn void register_refuses_a_loader_during_a_load() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register(assets::loader{Page}({ "page" }, &load_page_and_register));

        (void)registry.load(PAGE);

        test::eq(machine.heard.count("during a load"), 1);
    };
}

fn void release_refuses_a_type_that_only_shares_the_name_when_there_is_no_loader() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        registry.unregister(note_loader());

        registry.release((assets::Handle{other::Note}){ 1 });

        registry.register(note_loader());
        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void release_works_when_a_type_that_shares_the_name_took_the_loader() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        registry.unregister(note_loader());
        registry.register(assets::loader{other::Note}({ "txt" }, &load_other));

        registry.release(FIRST);

        other::Note*? note = registry.load((assets::Handle{other::Note}){ 1 });
        test::eq(@ok(note), true);
    };
}

fn void get_does_not_give_what_the_loader_of_a_type_that_shares_the_name_makes() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)registry.load(FIRST);
        registry.unregister(note_loader());
        registry.register(assets::loader{other::Note}({ "txt" }, &load_other));

        Note*? note = registry.get(FIRST);

        test::eq(@catch(note), assets::NOT_LOADED);
    };
}
