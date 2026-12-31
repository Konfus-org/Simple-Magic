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

fn void a_block_can_have_vectors_of_each_kind() @test
{
    @with_material("uniform Params { bvec2 a; uvec3 b; vec4 c; uint d; } params;\n" +++ SURFACE; String material)
    {
        check_has(material, `{ type : bool2, name : "a" }, { type : uint3, name : "b" }`);
        check_has(material, `{ type : float4, name : "c" }, { type : uint, name : "d" }`);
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
    const String SHADER = "#pragma fragment\n#ifdef A\nfloat first(\n#else\nfloat second(\n#endif\n);\nfloat last;\n"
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

fn void the_material_has_what_each_shader_needs() @test
{
    @with_material(SURFACE; String material)
    {
        test::eq(material.starts_with("material {\n    name : shader,\n"), true);
        test::eq(material.ends_with("}\n}\n"), true);
        check_has(material, "    requires : [ uv0, tangents ],\n");
        check_has_not(material, "refractionMode");
    };
}

fn void a_shader_with_refraction_says_how_it_bends_the_light() @test
{
    @with_material("#pragma refraction\n" +++ SURFACE; String material)
    {
        check_has(material, "    refractionMode : screenspace,\n    refractionType : solid,\n");
    };
}

fn void the_lines_that_the_translator_reads_are_not_in_the_material() @test
{
    const FakeFile[*] FILES = {
        { "a.glsl", "#include \"b.glsl\"\n#pragma unlit\n  uniform sampler2D map;\n" +++ SURFACE },
        { "b.glsl", "float one;" },
    };
    @with_files(FILES[..]; String material, Machine* machine)
    {
        check_has(material, `name : "map"`);
        check_has_not(material, "#include");
        check_has_not(material, "#pragma");
        check_has_not(material, "uniform");
        check_has(material, "#line 1 1\nfloat userone;\n#line 2 0\n"); // Line 2 comes after line 1 of a different file.
    };
}

fn void a_file_can_be_included_two_times() @test
{
    const FakeFile[*] FILES = {
        { "a.glsl", "#include \"b.glsl\"\n#include \"b.glsl\"\n" +++ SURFACE },
        { "b.glsl", "float one;\n" },
    };
    @with_files(FILES[..]; String material, Machine* machine)
    {
        check_has(material, "// File 2 is b.glsl.");
    };
}

fn void an_include_with_no_name_in_quotes_stays_for_matc() @test
{
    @with_material("#include <a>\n#include \"\"\n" +++ SURFACE; String material)
    {
        check_has(material, "#include <");
        check_has(material, "#include \"\"\n");
    };
}

fn void a_shader_file_that_is_not_there_is_refused() @test
{
    support::@with_machine(; Machine* machine)
    {
        platform::FileSystem disk = { .api = support::FILES, .backend = machine };
        debug::Log log = { .is_open = true };
        defer log.free();
        log.register_sink(&machine.heard);

        test::@error(shaders::try_translate(tmem, &disk, &log, "Assets/none.glsl"), shaders::BAD_SHADER);

        test::eq(machine.heard.count("Cannot read it."), 1);
    };
}

fn void a_comment_is_one_blank() @test
{
    const String SHADER = "#pragma fragment\nfloat/**/one; /*/ float two; */ float three;\n" +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "float userone;   float userthree;\n");
    };
}

fn void a_name_in_a_number_is_not_a_name() @test
{
    @with_material("#pragma fragment\nfloat e5;\nfloat big = 1e5;\n" +++ SURFACE[17..]; String material)
    {
        check_has(material, "float userbig = 1e5;");
    };
}

fn void a_word_that_contains_a_different_word_is_not_that_word() @test
{
    @with_material("float uniforms;\nfloat my_uniform;\n#pragmas unlit\n" +++ SURFACE; String material)
    {
        check_has(material, "float useruniforms;\nfloat usermy_uniform;\n");
        check_has(material, "shadingModel : lit,");
        check_has_not(material, "parameters");
    };
}

fn void the_names_after_the_parameters_of_a_macro_are_names() @test
{
    const String SHADER = "#pragma fragment\nfloat size;\n#define ADD(x) size + x\n#define LOW (size)\n"
        +++ "#define FLAG\n#ifdef GL_ES\n#endif\n" +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "#define userADD(x) usersize + x\n");
        check_has(material, "#define userLOW (usersize)\n");
        check_has(material, "#define userFLAG\n");
        check_has(material, "#ifdef GL_ES\n");
    };
}

fn void a_macro_that_stands_for_a_field_has_one_name() @test
{
    const String SHADER = "#pragma fragment\n#define PART xy\nvec2 both(vec4 all) { return all.PART; }\n"
        +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "#define userPART xy\n");
        check_has(material, "return all.userPART;");
    };
}

fn void an_if_in_an_if_keeps_the_depth() @test
{
    const String SHADER = "#pragma fragment\n#ifdef A\nfloat first(\n#ifdef B\nfloat x\n#endif\n#else\n"
        +++ "float second(\n#endif\n);\nfloat last;\n" +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "float userlast;");
    };
}

fn void an_else_with_no_if_stays_for_matc() @test
{
    @with_material("#pragma fragment\n#else\n#endif\n" +++ SURFACE[17..]; String material)
    {
        check_has(material, "#else\n#endif\n");
    };
}

fn void a_built_in_type_after_a_name_keeps_its_name() @test
{
    const String SHADER = "#pragma fragment\n#define FAST\nFAST float a() { return 1.0; }\nFAST mat3 b;\n"
        +++ "FAST isampler2D c;\nFAST sampler2D d;\nFAST void e() { }\nFAST uvec4 f;\n" +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "userFAST float usera()");
        check_has(material, "userFAST mat3 userb;");
        check_has(material, "userFAST isampler2D userc;");
        check_has(material, "userFAST sampler2D userd;");
        check_has(material, "userFAST void usere()");
        check_has(material, "userFAST uvec4 userf;");
    };
}

fn void a_name_that_looks_like_a_type_is_a_name() @test
{
    const String SHADER = "#pragma fragment\nfloat sampler;\nfloat sampler_size;\nfloat vec5;\nfloat mat9;\n";
    @with_material(SHADER +++ SURFACE[17..]; String material)
    {
        check_has(material, "float usersampler;\nfloat usersampler_size;\nfloat uservec5;\nfloat usermat9;\n");
    };
}

fn void a_name_after_an_array_type_or_a_struct_is_a_declaration() @test
{
    const String SHADER = "#pragma fragment\nfloat[2] pair;\nstruct { float HEIGHT; } first;\n" +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "float[2] userpair;");
        check_has(material, "struct { float HEIGHT; } userfirst;");
    };
}

fn void a_macro_of_filament_keeps_its_name() @test
{
    const String SHADER = "#pragma fragment\nvoid surface(inout Surface surface)\n{\n"
        +++ "    float x = 2.0 * M_PI;\n    if (x > 1.0) { }\n    M_CALL(x);\n    x = 1.0, M_LAST;\n}\n";
    @with_material(SHADER; String material)
    {
        check_has(material, "2.0 * M_PI;\n");
        check_has(material, "    M_CALL(x);\n");
        check_has(material, "    x = 1.0, M_LAST;\n");
    };
}

fn void a_uniform_that_is_wrong_says_the_place() @test
{
    check_refused("uniform P { float a; };\n" +++ SURFACE, "A uniform block needs one name after its `}`.", 1);
    check_refused("uniform P { float a, a; } p;\n" +++ SURFACE, "`a` is there two times.", 1);
    check_refused("uniform sampler2D a;\nuniform P { float b; } a;\n" +++ SURFACE, "`a` is there two times.", 2);
    check_refused("uniform sampler2D a;\n#define a 1\n" +++ SURFACE, "`a` is also the name of a uniform.", 2);
    const String REASON = "A uniform is one `sampler2D`, or a block with the numbers.";
    check_refused("uniform sampler2D 2a;\n" +++ SURFACE, REASON, 1);
    check_refused("uniform sampler2D a b;\n" +++ SURFACE, REASON, 1);
    check_refused("uniform sampler2D ;\n" +++ SURFACE, REASON, 1);
}

fn void a_part_needs_its_function_with_the_right_form() @test
{
    const String SURFACE_REASON = "This part needs `void surface(inout Surface surface) { ... }`.";
    check_refused("#pragma fragment\nvoid surface() { }\n", SURFACE_REASON, 1);
    check_refused("#pragma fragment\nvoid other(inout Surface surface) { }\n", SURFACE_REASON, 1);
    check_refused("#pragma fragment\nvoid surface(inout Vertex surface) { }\n", SURFACE_REASON, 1);
    check_refused("#pragma vertex\n" +++ SURFACE, "This part needs `void vertex(inout Vertex vertex) { ... }`.", 1);
}

fn void a_shader_with_windows_lines_has_no_carriage_return() @test
{
    @with_material("float one;\r\n#pragma unlit\r\n" +++ SURFACE; String material)
    {
        check_has(material, "float userone;\n");
        check_has(material, "shadingModel : unlit,");
        check_has_not(material, "\r\nfloat");
        check_has_not(material, "userone;\r");
    };
}

fn void each_part_starts_with_its_prelude() @test
{
    @with_material("#pragma vertex\nvoid vertex(inout Vertex vertex) { }\n" +++ SURFACE; String material)
    {
        check_has(material, "void materialVertex(");
        check_has(material, "void material(");
    };
}

fn void a_parameter_of_one_macro_is_a_name_in_the_next() @test
{
    const String SHADER = "#pragma fragment\nfloat size;\n#define FIRST(size) size\n#define SECOND size\n"
        +++ "#define highp\n" +++ SURFACE[17..];
    @with_material(SHADER; String material)
    {
        check_has(material, "#define userFIRST(size) size\n#define userSECOND usersize\n#define highp\n");
    };
}

fn void a_vertex_part_needs_its_own_function() @test
{
    const String REASON = "This part needs `void vertex(inout Vertex vertex) { ... }`.";
    check_refused("#pragma vertex\nvoid other() { }\n" +++ SURFACE, REASON, 1);
}

fn void a_function_of_the_contract_in_a_branch_is_refused() @test
{
    const String SURFACE_IN_IF = "#pragma fragment\n#ifdef A\n" +++ SURFACE[17..] +++ "#endif\n";
    check_refused(SURFACE_IN_IF, "The function `surface` cannot be in an `#if`. Put the `#if` in it.", 4);
    const String VERTEX_IN_ELSE = "#pragma vertex\n#ifdef A\n#else\nvoid vertex(inout Vertex vertex)\n{\n}\n#endif\n";
    check_refused(VERTEX_IN_ELSE +++ SURFACE, "The function `vertex` cannot be in an `#if`. Put the `#if` in it.", 5);
}

fn void a_function_after_a_branch_is_not_refused() @test
{
    @with_material("#pragma fragment\n#ifdef A\n#endif\n" +++ SURFACE[17..]; String material)
    {
        check_has(material, "void surface(inout Surface surface)");
    };
}

fn void a_brace_with_no_partner_is_refused() @test
{
    const String OPEN = "The `{` of this line has no `}`.";
    const String CLOSE = "This `}` has no `{`.";
    check_refused("#pragma fragment\nvoid surface(inout Surface surface)\n{\n    if (true) {\n}\n", OPEN, 3);
    check_refused(SURFACE +++ "}\n", CLOSE, 5);
    check_refused("float a() {\n#pragma vertex\n" +++ SURFACE, OPEN, 1);
    const String TWO_IN_BRANCHES = "#pragma fragment\n#ifdef A\nvoid f() {\n#else\nvoid g() {\n#endif\n}\n";
    check_refused(TWO_IN_BRANCHES +++ SURFACE[17..], OPEN, 3);
}

fn void a_brace_can_have_its_partner_in_a_different_branch_or_a_macro() @test
{
    const String IN_BRANCHES = "#pragma fragment\nvoid f() {\n#ifdef A\nif (true) {\n#else\nint i;\n#endif\n"
        +++ "#ifdef A\n}\n#endif\n}\n" +++ SURFACE[17..];
    @with_material(IN_BRANCHES; String material)
    {
        check_has(material, "if (true) {\n");
    };

    const String IN_MACRO = "#pragma fragment\n#define LOOP for (;;) {\nvoid f() { LOOP } }\n" +++ SURFACE[17..];
    @with_material(IN_MACRO; String material)
    {
        check_has(material, "{ userLOOP } }");
    };

    // Each part has the lines before the first one, so each one closes the brace.
    const String BEFORE_PARTS = "#define LOOP for (;;) {\n#pragma vertex\nvoid vertex(inout Vertex vertex) { LOOP } }\n"
        +++ "#pragma fragment\nvoid surface(inout Surface surface) { LOOP } }\n";
    @with_material(BEFORE_PARTS; String material)
    {
        check_has(material, "surface) { userLOOP } }");
    };
    check_refused("\n#define LOOP for (;;) {\n" +++ SURFACE, "The `{` of this line has no `}`.", 2);
}

fn void an_include_in_an_include_has_its_folder() @test
{
    const FakeFile[*] FILES = {
        { "water.glsl", "#include \"lib/b.glsl\"\n" +++ SURFACE },
        { "lib/b.glsl", "#include \"c.glsl\"\n" },
        { "lib/c.glsl", "float x;\n" },
    };
    @with_files(FILES[..]; String material, Machine* machine)
    {
        check_has(material, "// File 1 is lib/b.glsl.\n// File 2 is lib/c.glsl.\n");
    };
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
        log.register_sink(&places);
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
