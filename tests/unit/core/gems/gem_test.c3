<* Tests of the asset serializer of a gem: it goes with the gem, and so do the assets that it loaded. *>
module magic::tests::gems;
import std::encoding::json, magic, magic::tests::assets, magic::tests::gems::other;

// --- Constants and faults ---

const FakeFile[*] NOTE_FILES = { tests::assets::FIRST_FILE, tests::assets::FIRST_META };

const FakeLibrary[*] ARCHIVE = { { .file = "archive" +++ platform::LIBRARY_EXT, .describe = &describe_archive } };

// --- Types ---

<* A component of the gem. *>
struct Dust @private
{
    float depth;
}

struct Taken @private
{
    int size;
}

// --- Public API ---

fn void a_gem_replaces_the_serializer_of_an_asset_type() @test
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

        (void)loaded(app, "archive").try_reload();

        test::eq(tests::assets::text_of(&app.assets, tests::assets::FIRST), tests::assets::FIRST_META.text);
    };
}

fn void the_component_types_of_a_gem_go_when_it_unloads() @test
{
    support::@with_app(libraries: ARCHIVE[..]; app::Application* app, Machine* machine)
    {
        sz types = app.world.component_types.len();

        app.gems.unload(loaded(app, "archive"));

        test::eq(app.world.component_types.len(), types - 1);
    };
}

fn void a_gem_is_told_if_its_component_type_is_registered() @test
{
    support::@with_app(libraries: ARCHIVE[..]; app::Application* app, Machine* machine)
    {
        test::eq(loaded(app, "archive").register_component(ecs::component_type{Dust}()), true);
        test::eq(loaded(app, "archive").register_component(ecs::component_type{Taken}()), true);
        test::eq(loaded(app, "archive").register_component(ecs::component_type{other::Taken}()), false);
    };
}

fn void a_gem_is_told_if_its_asset_serializer_is_registered() @test
{
    support::@with_app(libraries: ARCHIVE[..]; app::Application* app, Machine* machine)
    {
        test::eq(loaded(app, "archive").register_asset_serializer(tests::assets::note_serializer()), true);
    };
}

fn void the_baker_of_a_gem_is_gone_with_the_gem() @test
{
    support::@with_app(libraries: ARCHIVE[..]; app::Application* app, Machine* machine)
    {
        loaded(app, "archive").register_baker(assets::baker{Dust}(fn(bake, dust) {}));
        test::ne(app.assets.bakers.find(Dust::cname), null);

        app.gems.unload(loaded(app, "archive"));

        test::eq(app.assets.bakers.find(Dust::cname), null);
    };
}

fn void the_asset_trait_of_a_gem_is_gone_with_the_gem() @test
{
    support::@with_app(libraries: ARCHIVE[..]; app::Application* app, Machine* machine)
    {
        test::eq(loaded(app, "archive").register_asset_trait(assets::trait_type{Dust}()), true);
        test::eq(loaded(app, "archive").register_asset_trait(assets::trait_type{Taken}()), true);
        test::eq(loaded(app, "archive").register_asset_trait(assets::trait_type{other::Taken}()), false);
        test::eq(app.assets.trait_types.items.len(), 2);

        app.gems.unload(loaded(app, "archive"));

        test::eq(app.assets.trait_types.items.len(), 0);
    };
}

// --- Private API ---

<*
 @param [&in] self
 @param [&inout] out
*>
fn void Dust.save(&self, DString* out) => (void)json::marshal_to(out, *self);

<* @param [&inout] gem *>
fn void archive_on_load(gems::Gem* gem)
{
    gem.register_asset_serializer(tests::assets::meta_serializer());
    gem.register_component(ecs::component_type{Dust}());
}

<*
 Says if the assets of the gem are gone. A gem can close here the library that frees them.

 @param [&inout] gem
*>
fn void archive_on_unload(gems::Gem* gem)
{
    if (!tests::assets::text_of(&gem.app.assets, tests::assets::FIRST).len) gem.app.log.info("no assets are left");
}

<* @param [&out] out *>
fn uint describe_archive(void* out, uint abi)
{
    return gems::describe(
        out,
        abi,
        "archive",
        "1.0",
        "Registers an asset serializer",
        "The tests",
        hooks: { .on_load = &archive_on_load, .on_unload = &archive_on_unload }
    );
}

<* A component whose name a different module has too. *>
module magic::tests::gems::other;

struct Taken
{
    int size;
}
