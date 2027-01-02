<* Tests of the option `--bake`: what the app does in place of its run. *>
module magic::tests::cli;
import magic;

// --- Constants and faults ---

const FakeFile[*] SHADER = { { "water.glsl", "void surface() {}" }, { "water.glsl.meta", `{ "id": 7 }` } };

// --- Public API ---

fn void the_bake_option_bakes_the_assets_and_exits() @test
{
    support::@with_machine({ support::SHADER_GEM }, SHADER[..]; Machine* machine)
    {
        machine.running = true;
        app::Application app;

        int code = app.run({ "app", "--bake", "Out" }, machine.config());

        test::eq(code, 0);
        test::eq(machine.calls.count("compile_shader Assets/water.glsl"), 1);
        test::eq(machine.calls.count("copy_file Baked/water.glsl.shader Out/water.glsl.shader"), 1);
        test::eq(machine.updates, 0u);
    };
}

fn void an_app_that_bakes_opens_no_window() @test
{
    support::@with_machine({ support::SHADER_GEM }, SHADER[..]; Machine* machine)
    {
        app::Application app;

        app.run({ "app", "--bake" }, machine.config());

        test::eq(machine.calls.count("open_window"), 0);
    };
}

fn void a_mistake_in_an_asset_gives_the_exit_code_1() @test
{
    support::@with_machine({ support::SHADER_GEM }, SHADER[..]; Machine* machine)
    {
        machine.shader_error = "water.glsl:2: No such name.";
        app::Application app;

        int code = app.run({ "app", "--bake" }, machine.config());

        test::eq(code, 1);
        test::eq(machine.heard.count("water.glsl:2: No such name."), 1);
        test::eq(machine.calls.count("write_file Assets"), 0);
    };
}

fn void a_shader_that_no_gem_bakes_gives_the_exit_code_1() @test
{
    support::@with_machine(files: SHADER[..]; Machine* machine)
    {
        app::Application app;

        int code = app.run({ "app", "--bake", "Out" }, machine.config());

        test::eq(code, 1);
        test::eq(machine.calls.count("copy_file"), 0);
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
        test::eq(machine.calls.count("copy_file Baked/a.song.song Out/a.song.song"), 1);
        test::eq(singer.has_loaded, true);
        test::eq(machine.calls.count("write_file Baked/a.song.song "), 1); // The load already did it.
    };
}

fn void the_bake_option_does_not_bake_an_asset_that_did_not_load() @test
{
    support::@with_machine({ support::SHADER_GEM }, SHADER[..]; Machine* machine)
    {
        machine.shader_error = "water.glsl:2: No such name.";
        Painter painter = { .heard = &machine.heard };
        app::Config config = machine.config();
        config.hooks = &painter;
        app::Application app;

        int code = app.run({ "app", "--bake", "Out" }, config);

        test::eq(code, 1);
        test::eq(machine.calls.count("compile_shader"), 1);
        test::eq(machine.heard.count("water.glsl:2: No such name."), 1);
        test::eq(machine.heard.count("'Assets/water.glsl' is not baked"), 1);
        test::eq(machine.calls.count("copy_file"), 0);
    };
}

fn void the_bake_option_does_nothing_while_the_app_runs() @test
{
    support::@with_app(libraries: { support::SHADER_GEM }, files: SHADER[..]; app::Application* app, Machine* machine)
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
    support::@with_machine({ support::SHADER_GEM }, SHADER[..]; Machine* machine)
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

fn void the_bake_option_writes_to_the_baked_folder_of_the_app() @test
{
    support::@with_machine({ support::SHADER_GEM }, SHADER[..]; Machine* machine)
    {
        app::Config config = machine.config();
        config.dirs.baked_folder = "Baked/here";
        app::Application app;

        int code = app.run({ "app", "--bake" }, config);

        test::eq(code, 0);
        test::eq(machine.calls.count("write_file Baked/here/water.glsl.shader "), 1);
        test::eq(machine.calls.count("copy_file"), 0);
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

<*
 @param [&in] self
 @param [&inout] out
*>
fn void Song.save(&self, DString* out) => out.append("la");

<* A program that registers a serializer in `on_init` and then loads a song. *>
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
    app.assets.register_serializer(assets::serializer{Song}({ "song" }, fn(source, song) {}));
    app.assets.register_baker(assets::baker{Song}(fn(bake, song) {}));
    self.has_loaded = @ok(assets::try_load(&app.assets, (assets::Handle{Song}){ 7 }));
}

<* A program that loads a shader in `on_init`. *>
struct Painter (app::Hooks)
{
    Heard* heard; // Gets the log. Not owned.
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Painter.on_open(&self, app::Application* app) @dynamic => app.log.register_sink(self.heard);

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Painter.on_init(&self, app::Application* app) @dynamic
{
    (void)assets::try_load(&app.assets, (assets::Handle{assets::Shader}){ 7 });
}
