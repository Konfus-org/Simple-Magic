<* Tests of the asset serializer of a gem: it goes with the gem, and so do the assets that it loaded. *>
module magic::tests::gems;
import magic, magic::tests::assets, magic::tests::gems::other;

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
        test::ne(app.assets.bakers.find(type_id(Dust)), null);

        app.gems.unload(loaded(app, "archive"));

        test::eq(app.assets.bakers.find(type_id(Dust)), null);
    };
}

fn void a_new_source_version_of_a_gem_bakes_only_its_types_again() @test
{
    FakeFile[*] files = {
        { "b.glsl", "" }, { "b.glsl.meta", `{ "id": 2 }` }, { "c.model", `{}` }, { "c.model.meta", `{ "id": 3 }` }
    };
    support::@with_app(libraries: { support::SHADER_GEM }, files: files[..]; app::Application* app, Machine* machine)
    {
        app.assets.register_baker(assets::baker{assets::Model}(fn(bake, model) {}));
        test::eq(app.assets.bake_all(""), true);
        gems::Gem* gem = loaded(app, "shaders");
        gem.unload();
        gem.description.source_version = 12;
        gem.load();

        test::eq(app.assets.bake_all(""), true);

        test::eq(machine.heard.count("Baking 'Assets/b.glsl'"), 2);
        test::eq(machine.heard.count("Baking 'Assets/c.model'"), 1);
    };
}

fn void the_serializer_of_a_gem_has_the_source_version_of_the_gem() @test
{
    support::@with_app(libraries: ARCHIVE[..]; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "archive");
        ulong before = app.assets.serializers.items[^1].version;
        gem.unload();
        gem.description.source_version = 12;
        gem.load();

        test::ne(app.assets.serializers.items[^1].version, before);
    };
}

<* The version of a JSON serializer is new after a change of its type, also if the gem does not name the file of it. *>
fn void the_serializer_of_a_gem_keeps_its_own_version_too() @test
{
    support::@with_app(libraries: ARCHIVE[..]; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "archive");
        gem.register_asset_serializer(assets::json_serializer{Dust}());
        ulong dust = app.assets.serializers.items[^1].version;

        gem.register_asset_serializer(assets::json_serializer{Taken}());

        test::ne(app.assets.serializers.items[^1].version, dust);
    };
}

fn void the_baker_of_a_gem_gets_the_state_of_the_gem() @test
{
    FakeFile[*] files = { { "c.model", `{}` }, { "c.model.meta", `{ "id": 3 }` } };
    support::@with_app(libraries: ARCHIVE[..], files: files[..]; app::Application* app, Machine* machine)
    {
        gems::Gem* gem = loaded(app, "archive");
        uint bakes;
        gem.state = &bakes;
        defer gem.state = null;
        gem.register_baker(assets::baker{assets::Model}(fn(bake, model) => (void)(*(uint*)bake.state)++));
        // The one of a program, which has no state.
        app.assets.register_baker(assets::baker{assets::Model}(fn(bake, model)
        {
            if (bake.state) return NOT_FOUND~;
        }));

        test::eq(app.assets.bake_all(""), true);

        test::eq(bakes, 1u);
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
