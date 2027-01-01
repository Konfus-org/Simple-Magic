<* Tests of the option `--bake`: what the app does in place of its run. *>
module magic::tests::cli;
import magic;

// --- Constants and faults ---

const FakeFile[*] SHADER = { { "water.glsl", "void surface() {}" }, { "water.glsl.meta", `{ "id": 7 }` } };

// --- Public API ---

fn void the_bake_option_bakes_the_assets_and_exits() @test
{
    support::@with_machine(files: SHADER[..]; Machine* machine)
    {
        machine.running = true;
        app::Application app;

        int code = app.run({ "app", "--bake", "Out" }, machine.config());

        test::eq(code, 0);
        test::eq(machine.calls.count("compile_shader Assets/water.glsl"), 1);
        test::eq(machine.calls.count("write_file Out/water.glsl"), 1);
        test::eq(machine.updates, 0u);
    };
}

fn void an_app_that_bakes_opens_no_window() @test
{
    support::@with_machine(files: SHADER[..]; Machine* machine)
    {
        app::Application app;

        app.run({ "app", "--bake" }, machine.config());

        test::eq(machine.calls.count("open_window"), 0);
    };
}

fn void a_mistake_in_an_asset_gives_the_exit_code_1() @test
{
    support::@with_machine(files: SHADER[..]; Machine* machine)
    {
        machine.shader_error = "water.glsl:2: No such name.";
        app::Application app;

        int code = app.run({ "app", "--bake" }, machine.config());

        test::eq(code, 1);
        test::eq(machine.heard.count("water.glsl:2: No such name."), 1);
        test::eq(machine.calls.count("write_file Assets"), 0);
    };
}

fn void a_bake_with_no_folder_of_assets_gives_the_exit_code_1() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;

        int code = app.run({ "app", "--bake" }, machine.config());

        test::eq(code, 1);
        test::eq(machine.heard.count("with assets to bake"), 1);
    };
}

fn void the_bake_option_bakes_what_the_program_registers_in_on_init() @test
{
    FakeFile[*] files = { { "a.song", "la" }, { "a.song.meta", `{ "id": 7 }` } };
    support::@with_machine(files: files[..]; Machine* machine)
    {
        Singer singer;
        app::Config config = machine.config();
        config.hooks = &singer;
        app::Application app;

        int code = app.run({ "app", "--bake", "Out" }, config);

        test::eq(code, 0);
        test::eq(machine.calls.count("write_file Out/a.song"), 1);
        test::eq(singer.has_loaded, false); // A load would bake the file one more time.
    };
}

fn void the_bake_option_does_nothing_while_the_app_runs() @test
{
    support::@with_app(files: SHADER[..]; app::Application* app, Machine* machine)
    {
        app.commands.queue.push("bake", {});

        app.commands.process_queue(app);

        test::eq(app.state, app::State.RUNNING);
        test::eq(machine.calls.count("compile_shader"), 0);
        test::eq(machine.heard.count("--bake is only for the start of an app."), 1);
    };
}

fn void an_app_that_bakes_makes_no_copy_of_its_gems() @test
{
    FakeLibrary[*] libraries = { { .file = "a" +++ platform::LIBRARY_EXT, .stamp = 1 } };
    support::@with_machine(libraries[..], SHADER[..]; Machine* machine)
    {
        app::Application app;

        app.run({ "app", "--bake" }, machine.config());

        test::eq(machine.calls.count("try_open_library a"), 1);
        test::eq(machine.calls.count("copy_file"), 0);
    };
}

fn void a_program_that_fails_in_on_init_gives_the_exit_code_1_and_bakes_nothing() @test
{
    support::@with_machine(files: SHADER[..]; Machine* machine)
    {
        Failing failing;
        app::Config config = machine.config();
        config.hooks = &failing;
        app::Application app;

        int code = app.run({ "app", "--bake" }, config);

        test::eq(code, 1);
        test::eq(machine.calls.count("compile_shader"), 0);
    };
}

fn void the_bake_option_fills_the_cache_of_the_app() @test
{
    support::@with_machine(files: SHADER[..]; Machine* machine)
    {
        app::Config config = machine.config();
        config.dirs = { .root = ".", .gem_folder = "Gems", .asset_folder = "Assets", .cache_folder = "Cache" };
        app::Application app;

        int code = app.run({ "app", "--bake" }, config);

        test::eq(code, 0);
        test::eq(machine.calls.count("create_dir Cache"), 1);
        test::eq(machine.calls.count("write_file Cache/"), 1);
    };
}

// --- Private API ---

<* A program that cannot start. *>
struct Failing (app::Hooks)
{
    bool is_unused;
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Failing.on_init(&self, app::Application* app) @dynamic
{
    app.state = ERROR;
}

<* An asset type of a program. *>
struct Song
{
    int notes;
}

<* A program that registers a loader in `on_init` and then loads a song. *>
struct Singer (app::Hooks)
{
    bool has_loaded;
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Singer.on_init(&self, app::Application* app) @dynamic
{
    app.assets.register_loader(assets::loader{Song}({ "song" }, fn(source, song) {}, null, &try_bake_song));
    self.has_loaded = @ok(assets::try_load(&app.assets, (assets::Handle{Song}){ 7 }));
}

<* @param [&in] source *>
fn char[]? try_bake_song(assets::Source* source, Allocator allocator) => (char[])"LA".copy(allocator);
