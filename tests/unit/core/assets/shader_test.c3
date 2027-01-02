<* Tests of the serializer of the shaders: what compiles, and what happens to a shader that does not. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const FakeFile[*] SHADER_FILES = {
    { "water.glsl", "void surface() {}" },
    { "water.glsl.meta", `{ "id": 7 }` },
};

const assets::Handle{assets::Shader} WATER = { 7 };

// --- Public API ---

fn void a_shader_that_is_a_text_compiles_when_it_loads() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        assets::Shader* water = assets::try_load(&app.assets, WATER)!!;

        test::eq(water.code.len, 1);
        test::eq(water.code[0], 1);
        test::eq(machine.calls.count("compile_shader Assets/water.glsl"), 1);
    };
}

fn void a_shader_that_is_baked_loads_as_it_is() @test
{
    FakeFile[*] files = { { "water.glsl.shader", "co\0de" }, { "water.glsl.shader.meta", `{ "id": 7 }` } };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        // As in a release, which has no baker.
        app.assets.unregister_baker(assets::shader_baker());

        assets::Shader* water = assets::try_load(&app.assets, WATER)!!;

        test::eq((String)water.code, "co\0de");
        test::eq(machine.calls.count("compile_shader"), 0);
    };
}

fn void write_gives_the_code() @test
{
    DString file;
    file.init(mem);
    defer file.free();

    (assets::Shader){ .code = (char[])"co\0de"[..] }.save(&file);

    test::eq(file.str_view(), "co\0de");
}

fn void each_mistake_in_a_shader_gets_a_line_in_the_log() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        machine.shader_error = "water.glsl:2: No such name.\nwater.glsl:5: No such type.\n";

        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        test::eq(machine.heard.count("water.glsl:2: No such name."), 1);
        test::eq(machine.heard.count("water.glsl:5: No such type."), 1);
        test::eq(machine.heard.count("'Assets/water.glsl' is not baked"), 1);
    };
}

fn void a_shader_stays_when_its_new_text_does_not_compile() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        assets::try_load(&app.assets, WATER)!!;
        ulong version = assets::try_version(&app.assets, WATER)!!;
        machine.shader_error = "water.glsl:2: No such name.";
        machine.files[0].text = "void surface() { no }";

        app.assets.reload("Assets/water.glsl");

        test::eq(assets::try_get(&app.assets, WATER)!!.code[0], 1);
        test::eq(assets::try_version(&app.assets, WATER)!!, version);
    };
}

fn void a_shader_changes_after_its_text_is_right_again() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        assets::try_load(&app.assets, WATER)!!;
        machine.shader_error = "water.glsl:2: No such name.";
        machine.files[0].text = "void surface() { no }";
        app.assets.reload("Assets/water.glsl");
        machine.shader_error = "";

        app.assets.reload("Assets/water.glsl");

        test::eq(assets::try_get(&app.assets, WATER)!!.code[0], 2);
    };
}

fn void an_app_whose_gems_compile_no_shader_says_so() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        app.shader_compiler.api = graphics::COMPILER_DEFAULTS;

        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        test::eq(machine.heard.count("No gem compiles shaders."), 1);
    };
}

fn void a_registry_with_no_compiler_says_so() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        app.assets.shader_compiler = null;

        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        test::eq(machine.heard.count("there is no shader compiler"), 1);
    };
}
