<* Tests of the asset loader of a gem: it goes with the gem, and so do the assets that it loaded. *>
module magic::tests::gems;
import magic, magic::tests::assets;

// --- Constants and faults ---

const FakeFile[*] NOTE_FILES = { tests::assets::FIRST_FILE, tests::assets::FIRST_META };

const FakeLibrary[*] ARCHIVE = { { .file = "archive" +++ platform::LIBRARY_EXT, .describe = &describe_archive } };

// --- Public API ---

fn void a_gem_replaces_the_loader_of_an_asset_type() @test
{
    support::@with_app(libraries: ARCHIVE[..], files: NOTE_FILES[..]; app::Application* app, Machine* machine)
    {
        (void)assets::try_load(&app.assets, tests::assets::FIRST);

        test::eq(tests::assets::text_of(&app.assets, tests::assets::FIRST), tests::assets::FIRST_META.text);
    };
}

fn void the_assets_of_a_gem_go_when_it_unloads() @test
{
    support::@with_app(libraries: ARCHIVE[..], files: NOTE_FILES[..]; app::Application* app, Machine* machine)
    {
        (void)assets::try_load(&app.assets, tests::assets::FIRST);

        app.gems.unload(loaded(app, "archive"));

        test::eq(tests::assets::text_of(&app.assets, tests::assets::FIRST), "");
    };
}

fn void the_assets_of_a_gem_go_before_its_on_unload() @test
{
    support::@with_app(libraries: ARCHIVE[..], files: NOTE_FILES[..]; app::Application* app, Machine* machine)
    {
        (void)assets::try_load(&app.assets, tests::assets::FIRST);

        app.gems.unload(loaded(app, "archive"));

        test::eq(machine.heard.count("no assets are left"), 1);
    };
}

fn void a_hot_reload_of_a_gem_keeps_the_users_of_its_assets() @test
{
    support::@with_app(libraries: ARCHIVE[..], files: NOTE_FILES[..]; app::Application* app, Machine* machine)
    {
        (void)assets::try_load(&app.assets, tests::assets::FIRST);

        loaded(app, "archive").reload();

        test::eq(tests::assets::text_of(&app.assets, tests::assets::FIRST), tests::assets::FIRST_META.text);
    };
}

// --- Private API ---

<* @param [&inout] gem *>
fn void archive_on_load(gems::Gem* gem) => (void)gem.register_asset_loader(tests::assets::meta_loader());

<*
 Says if the assets of the gem are gone. A gem can close here the library that frees them.

 @param [&inout] gem
*>
fn void archive_on_unload(gems::Gem* gem)
{
    if (!tests::assets::text_of(&gem.owner.assets, tests::assets::FIRST).len) gem.owner.log.info("no assets are left");
}

<* @param [&out] desc *>
fn uint describe_archive(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "archive",
        "1.0",
        "Registers an asset loader",
        "The tests",
        hooks: { .on_load = &archive_on_load, .on_unload = &archive_on_unload }
    );
}
