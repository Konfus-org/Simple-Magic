<* Tests of the reload of an asset. The tests of the registry have the loads and the unloads. *>
module magic::tests::assets;
import magic;

// --- Public API ---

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
    };
}
