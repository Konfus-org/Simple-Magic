<* Tests of the reload and the version of an asset. The tests of the registry have the loads and the unloads. *>
module magic::tests::assets;
import magic;

// --- Public API ---

fn void a_reload_that_needs_the_asset_itself_leaves_the_old_one() @test
{
    FakeFile[*] files = { PAGE_FILE, PAGE_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::serializer{Page}({ "page" }, &try_load_itself_if_it_has_text));
        (void)assets::try_load(registry, PAGE);
        machine.files[0].text = "itself";

        test::eq(@catch(assets::try_reload(registry, PAGE)), assets::NOT_LOADED);

        assets::unload(registry, PAGE);
        test::eq(@catch(assets::try_get(registry, PAGE)), assets::NOT_LOADED);
    };
}

fn void try_reload_reads_the_file_again() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[0].text = "two";

        (void)assets::try_reload(registry, FIRST);

        test::eq(text_of(registry, FIRST), "two");
    };
}

fn void try_reload_keeps_the_asset_if_the_file_does_not_load() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[0].text = "";

        fault reason = @catch(assets::try_reload(registry, FIRST));

        test::eq(reason, assets::NOT_LOADED);
        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void try_reload_frees_the_old_asset() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        sz live = machine.backing.live;

        (void)assets::try_reload(registry, FIRST);

        test::eq(machine.backing.live, live);
    };
}

fn void try_reload_keeps_what_the_asset_needs() @test
{
    @with_assets(PAGE_AND_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, PAGE);

        (void)assets::try_reload(registry, PAGE);

        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void try_reload_of_an_asset_with_no_user_gives_a_fault() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        fault reason = @catch(assets::try_reload(registry, FIRST));

        test::eq(reason, assets::NOT_LOADED);
        test::eq(machine.heard.problems, 0); // It is not a load that failed.
    };
}

fn void try_version_gives_a_new_number_after_a_reload() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        ulong before = assets::try_version(registry, FIRST) ?? 0;

        (void)assets::try_reload(registry, FIRST);

        test::ne(assets::try_version(registry, FIRST) ?? 0, before);
    };
}

fn void try_version_stays_the_same_with_no_load() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        ulong before = assets::try_version(registry, FIRST) ?? 0;

        test::eq(assets::try_version(registry, FIRST) ?? 0, before);
        test::ne(before, 0UL);
    };
}

fn void try_version_of_an_asset_with_no_user_gives_a_fault() @test
{
    @with_assets(ONE_NOTE[..]; assets::Registry* registry, Machine* machine)
    {
        test::eq(@catch(assets::try_version(registry, FIRST)), assets::NOT_LOADED);
    };
}

fn void a_failed_load_does_not_read_the_file_again() @test
{
    FakeFile[*] files = { { "first.txt", "" }, FIRST_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        sz reads = machine.calls.count("first.txt");

        fault reason = @catch(assets::try_load(registry, FIRST));

        test::eq(reason, assets::NOT_LOADED);
        test::eq(machine.calls.count("first.txt"), reads);
        test::eq(machine.heard.count("did not load"), 1);
    };
}

fn void a_failed_asset_loads_again_after_a_reload() @test
{
    FakeFile[*] files = { { "first.txt", "" }, FIRST_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        machine.files[0].text = "one";

        (void)assets::try_reload(registry, FIRST);

        test::@check(@ok(assets::try_load(registry, FIRST)), "the asset did not load");
        test::eq(text_of(registry, FIRST), "one");
    };
}

fn void an_asset_loads_again_after_a_reload_of_what_it_needs() @test
{
    FakeFile[*] files = { { "first.txt", "" }, FIRST_META, PAGE_FILE, PAGE_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, PAGE);
        machine.files[0].text = "one";

        (void)assets::try_reload(registry, FIRST);

        test::@check(@ok(assets::try_load(registry, PAGE)), "the page did not load");
    };
}

fn void a_failed_reload_does_not_change_the_version() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        (void)assets::try_load(registry, FIRST);
        ulong version = assets::try_version(registry, FIRST) ?? 0;
        machine.files[0].text = "";
        (void)assets::try_reload(registry, FIRST);

        (void)assets::try_reload(registry, FIRST);

        test::ne(version, 0UL);
        test::eq(assets::try_version(registry, FIRST) ?? 0, version);
        test::eq(text_of(registry, FIRST), "one");
    };
}
