<* Tests of the translator: the material definition that Filament gets from a shader of Magic. *>
module magic::tests::gems::filament;
import magic, filament::shaders;

// --- Constants and faults ---

const String SURFACE = "#pragma fragment\nvoid surface(inout Surface surface)\n{\n}\n";

// --- Public API ---

fn void a_shader_is_lit_and_opaque_by_default() @test
{
    @with_material(SURFACE; String material)
    {
        check_has(material, "shadingModel : lit,");
        check_has(material, "blending : opaque");
        check_has(material, "void surface(inout Surface surface)");
        check_has_not(material, "\nvertex {");
        check_has_not(material, "parameters");
    };
}

fn void the_pragmas_set_the_material() @test
{
    @with_material("#pragma unlit\n#pragma cutout\n#pragma two_sided\n" +++ SURFACE; String material)
    {
        check_has(material, "shadingModel : unlit,");
        check_has(material, "doubleSided : true,");
        check_has(material, "maskThreshold : 0.5,");
        check_has(material, "blending : masked");
        check_has(material, "#define USES_CUTOUT");
    };
}

fn void a_uniform_gets_the_name_that_filament_gives_it() @test
{
    const String SHADER = "uniform Params { vec4 tint; highp float speed, height; } params;\n"
        +++ "uniform sampler2D floor_map;\n#pragma fragment\n"
        +++ "void surface(inout Surface surface)\n{\n"
        +++ "    surface.color = texture(floor_map, surface.uv).rgb * params.speed;\n}\n";
    @with_material(SHADER; String material)
    {
        check_has(material, `{ type : float4, name : "tint" }, { type : float, name : "speed" }`);
        check_has(material, `{ type : float, name : "height" }, { type : sampler2d, name : "floor_map" }`);
        check_has(material, "texture(materialParams_floor_map, surface.uv).rgb * materialParams.speed;");
    };
}

fn void a_block_can_go_over_more_lines() @test
{
    const String SHADER = "uniform Params\n{\n    ivec2 size; // In pixels; not in metres.\n} params;\n" +++ SURFACE;
    @with_material(SHADER; String material)
    {
        check_has(material, `parameters : [ { type : int2, name : "size" } ],`);
    };
}

fn void a_global_name_gets_a_prefix_and_a_field_does_not() @test
{
    const String SHADER = "#pragma fragment\nstruct Wave { float height; };\n"
        +++ "float height(Wave wave) { return wave.height; }\n"
        +++ "void surface(inout Surface surface)\n{\n    float PI = 3.0;\n    float near = height(Wave(PI));\n}\n";
    @with_material(SHADER; String material)
    {
        check_has(material, "struct userWave { float height; };");
        check_has(material, "float userheight(userWave wave) { return wave.height; }");
        check_has(material, "float userPI = 3.0;");
        check_has(material, "float near = userheight(userWave(userPI));");
    };
}

fn void each_name_of_a_list_is_a_declaration() @test
{
    @with_material("#pragma fragment\nconst float LOW = 0.0, HIGH = 1.0;\n" +++ SURFACE[17..]; String material)
    {
        check_has(material, "const float userLOW = 0.0, userHIGH = 1.0;");
    };
}

fn void a_macro_parameter_keeps_its_name() @test
{
    const String SHADER = "#pragma fragment\nfloat size;\n#define PART(value, \\\n    size) value.size\n"
        +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "#define userPART(value, \\");
        check_has(material, "    size) value.size");
        check_has(material, "float usersize;");
    };
}

fn void each_branch_of_an_if_starts_at_the_same_depth() @test
{
    const String SHADER = "#pragma fragment\n#ifdef A\nvoid first() {\n#else\nvoid second() {\n#endif\n}\nfloat last;\n"
        +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "float userlast;");
    };
}

fn void a_comment_is_not_code() @test
{
    const String SHADER = "/* uniform float speed;\n#pragma unlit */ // #pragma cloth\n" +++ SURFACE;
    @with_material(SHADER; String material)
    {
        check_has(material, "shadingModel : lit,");
        check_has_not(material, "speed");
    };
}

fn void an_included_file_keeps_its_line_numbers() @test
{
    const FakeFile[*] FILES = {
        { "water.glsl", "#include \"lib/noise.glsl\"\n" +++ SURFACE },
        { "lib/noise.glsl", "\nfloat noise() { return 0.5; }\n" },
    };
    @with_files(FILES[..]; String material, Machine* machine)
    {
        check_has(material, "// File 1 is lib/noise.glsl.\n");
        check_has(material, "#line 1 1\n\nfloat usernoise() { return 0.5; }\n#line 2 0\n");
    };
}

fn void what_is_before_the_parts_is_in_both() @test
{
    const String SHADER = "float both() { return 1.0; }\n#pragma vertex\nvoid vertex(inout Vertex vertex) { }\n"
        +++ SURFACE;
    @with_material(SHADER; String material)
    {
        sz? fragment = material.index_of("\nfragment {");
        test::@check(@ok(fragment), "no fragment");
        check_has(material[..fragment ?? 0], "float userboth()");
        check_has(material[(fragment ?? 0)..], "float userboth()");
        check_has_not(material[(fragment ?? 0)..], "void vertex(");
    };
}

fn void a_shader_that_is_wrong_says_the_place() @test
{
    const String PARTS = "`#pragma vertex` and `#pragma fragment`.";
    check_refused("#pragma vertex\nvoid vertex(inout Vertex vertex) {}\n", "A shader needs `#pragma fragment`.", 0);
    check_refused("\n#pragma shiny\n", "`#pragma shiny` is not one that Magic knows.", 2);
    check_refused("#pragma lit\n#pragma unlit\n", "The shader is already `lit`.", 2);
    check_refused("#pragma fragment\n#pragma fragment\n", "`#pragma fragment` is there two times.", 2);
    check_refused("#pragma fragment\nuniform sampler2D a;\n", "A uniform must be before " +++ PARTS, 2);
    check_refused("uniform float speed;\n", "A uniform is one `sampler2D`, or a block with the numbers.", 1);
    check_refused("uniform Params { mat4 a; } params;\n", "`mat4 a` is not a type of 1 to 4 numbers and a name.", 1);
    const String BLOCKS = "uniform A { float a; } a;\nuniform B { float b; } b;\n";
    check_refused(BLOCKS, "A shader can have only one uniform block.", 2);
    check_refused("uniform Params {\n", "This uniform has no end.", 1);
    check_refused("uniform sampler2D time;\n", "`time` is a name of the contract of the shaders.", 1);
    check_refused("uniform sampler2D a;\nuniform sampler2D a;\n", "`a` is there two times.", 2);
    check_refused("#pragma fragment\n", "This part needs `void surface(inout Surface surface) { ... }`.", 1);
    check_refused("#include \"none.glsl\"\n", "Cannot read `Assets/none.glsl`.", 1);
    check_refused("#include \"a.glsl\"\n", "`Assets/a.glsl` includes itself.", 1);
}

fn void pragmas_that_do_not_go_together_are_refused() @test
{
    check_refused("#pragma cutout\n#pragma transparent\n" +++ SURFACE, "A shader cannot be `cutout`", 1);
    check_refused("#pragma cloth\n#pragma clear_coat\n" +++ SURFACE, "A clear coat is only for a `lit` shader.", 2);
    check_refused("#pragma transparent\n#pragma refraction\n" +++ SURFACE, "Refraction is only for a `lit`", 2);
}

// --- Private API ---

<* A sink that keeps the line number and the text. *>
struct Places (debug::LogSink)
{
    Heard* heard; // Not owned.
}

<*
 @param [&in] self
 @param [&in] line
*>
fn void Places.write(&self, debug::Line* line) @dynamic => @pool()
{
    self.heard.add(string::tformat("%d: %s", line.line, line.message));
}

<*
 Runs the body with the material of the first file, which is empty if the translator refuses it. `machine.heard` has
 what it logs.
*>
macro @with_files(FakeFile[] files; @body(String material, Machine* machine))
{
    support::@with_machine(files: files; Machine* machine)
    {
        platform::FileSystem disk = { .api = support::FILES, .backend = machine };
        Places places = { &machine.heard };
        debug::Log log = { .is_open = true };
        defer log.free();
        log.add_sink(&places);
        String path = string::format(mem, "%s/%s", support::ASSET_FOLDER, files[0].name);
        defer path.free(mem);
        String? material = shaders::try_translate(mem, &disk, &log, path);
        if (catch reason = material)
        {
            test::eq(reason, shaders::BAD_SHADER);
            @body("", machine);
        }
        else
        {
            defer material.free(mem);
            @body(material, machine);
        }
    };
}

<* Runs the body with the material of a shader, and fails the test if there is none. *>
macro @with_material(String shader; @body(String material))
{
    FakeFile[*] files = { { "a.glsl", shader } };
    @with_files(files[..]; String material, Machine* machine)
    {
        test::@check(material.len > 0, "the shader is refused: %s", machine.heard.at(0));
        @body(material);
    };
}

fn void check_refused(String shader, String reason, int line)
{
    FakeFile[*] files = { { "a.glsl", shader } };
    @with_files(files[..]; String material, Machine* machine)
    {
        test::eq(material, "");
        @pool()
        {
            String wanted = string::tformat("%d: %s", line, reason);
            test::@check(machine.heard.at(0).starts_with(wanted), "'%s' is not '%s'", machine.heard.at(0), wanted);
        };
    };
}

fn void check_has(String text, String part)
{
    test::@check(text.contains(part), "no '%s' in:\n%s", part, text);
}

fn void check_has_not(String text, String part)
{
    test::@check(!text.contains(part), "there is '%s' in:\n%s", part, text);
}
