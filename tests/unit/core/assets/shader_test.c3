<* Tests of the serializer of the shaders: what compiles, and what happens to a shader that does not. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const FakeFile[*] SHADER_FILES = {
    { "water.glsl", "void surface() {}" },
    { "water.glsl.meta", `{ "id": 7 }` },
};

const FakeLibrary[*] GEMS = { support::SHADER_GEM };

const assets::Handle{assets::Shader} WATER = { 7 };

// --- Public API ---

fn void a_shader_that_is_a_text_compiles_when_it_loads() @test
{
    support::@with_app(libraries: GEMS[..], files: SHADER_FILES[..]; app::Application* app, Machine* machine)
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

fn void a_shader_with_a_mistake_does_not_load() @test
{
    support::@with_app(libraries: GEMS[..], files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        machine.shader_error = "water.glsl:2: No such name.";

        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        test::eq(machine.heard.count("water.glsl:2: No such name."), 1);
        test::eq(machine.heard.count("'Assets/water.glsl' is not baked"), 1);
    };
}

fn void a_shader_stays_when_its_new_text_does_not_compile() @test
{
    support::@with_app(libraries: GEMS[..], files: SHADER_FILES[..]; app::Application* app, Machine* machine)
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
    support::@with_app(libraries: GEMS[..], files: SHADER_FILES[..]; app::Application* app, Machine* machine)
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

fn void a_shader_that_no_gem_bakes_does_not_load_and_says_so() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        test::eq(machine.heard.count("'Assets/water.glsl' is not baked, and no gem here bakes a "), 1);
    };
}

fn void a_shader_loads_when_a_trait_that_its_baker_needs_comes_late() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        machine.files[1].text = `{ "id": 7, "Gloss": {} }`;
        app.assets.register_baker(assets::baker{assets::Shader}(&try_polish));
        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        app.assets.register_trait(assets::trait_type{Gloss}());

        test::eq(app.assets.bake_all(""), true);
        test::eq(@ok(assets::try_load(&app.assets, WATER)), true);
    };
}

fn void the_baker_of_a_different_type_does_not_bake_a_shader() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        app.assets.register_baker(assets::baker{assets::Model}(fn(bake, model) {}));

        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        test::eq(machine.heard.count("'Assets/water.glsl' is not baked, and no gem here bakes a "), 1);
    };
}

fn void a_shader_does_not_load_as_its_text_if_a_different_type_reads_the_file_too() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(assets::serializer{Lyrics}({ "glsl" }, fn(source, lyrics) {}));

        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        test::eq(machine.heard.count("'Assets/water.glsl' is not baked, and no gem here bakes a "), 1);
    };
}

fn void a_different_type_loads_from_a_file_that_a_shader_cannot_use() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        app.assets.register_serializer(assets::serializer{Lyrics}({ "glsl" }, fn(source, lyrics) {}));
        app.assets.register_serializer(assets::shader_serializer());

        test::eq(@ok(assets::try_load(&app.assets, (assets::Handle{Lyrics}){ 7 })), true);
    };
}

fn void the_serializer_of_the_shaders_has_a_version() @test
{
    test::ne(assets::shader_serializer().version, 0UL);
}

fn void a_shader_loads_when_the_gem_that_bakes_it_comes_late() @test
{
    support::@with_app(files: SHADER_FILES[..]; app::Application* app, Machine* machine)
    {
        test::@error(assets::try_load(&app.assets, WATER), assets::NOT_LOADED);

        app.assets.register_baker(assets::baker{assets::Shader}(&support::try_compile_shader));

        test::eq(assets::try_load(&app.assets, WATER)!!.code[0], 1);
    };
}

// --- Private API ---

<* An asset type of a program that uses the same extension as the shaders. *>
struct Lyrics @private
{
    int lines;
}

<*
 @param [&in] self
 @param [&inout] out
*>
fn void Lyrics.save(&self, DString* out) => out.append("la");

<* A trait of a shader. *>
struct Gloss @private
{
    float amount;
}

<*
 A baker that needs the trait `Gloss`.

 @param [&inout] bake
 @param [&inout] shader
*>
fn void? try_polish(assets::Bake* bake, assets::Shader* shader) @private
{
    (void)bake.source.registry.try_get_trait((assets::Handle{assets::Shader}){ bake.source.id }, Gloss)!;
}
