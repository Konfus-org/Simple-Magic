<* Tests of the text that a person gets for a shader that does not compile. *>
module magic::tests::gems::filament;
import magic, filament::shaders;

// --- Public API ---

fn void a_mistake_has_the_file_and_the_line_of_the_shader() @test
{
    check_explained(
        "ERROR: 0:12: 'colour' : no such field \nERROR: 0:12: '' : compilation terminated \n"
            +++ "ERROR: 2 compilation errors.  No code generated.\n\n",
        "Assets/water.glsl:12: 'colour' : no such field\n"
    );
}

fn void a_mistake_in_an_included_file_has_the_name_of_that_file() @test
{
    check_explained("ERROR: 2:3: 'x' : syntax error\n", "Assets/waves.glsl:3: 'x' : syntax error\n");
}

fn void each_mistake_gets_its_line() @test
{
    check_explained(
        "ERROR: 0:1: 'a' : wrong\nERROR: 1:2: 'b' : wrong\n",
        "Assets/water.glsl:1: 'a' : wrong\nAssets/noise.glsl:2: 'b' : wrong\n"
    );
}

fn void an_output_that_names_no_line_stays_as_it_is() @test
{
    check_explained("The material has no name.\n", "Assets/water.glsl: The material has no name.\n");
}

fn void a_file_that_is_not_there_does_not_hide_the_output() @test
{
    check_explained("ERROR: 3:1: wrong\n", "Assets/water.glsl: ERROR: 3:1: wrong\n");
}

fn void the_messages_are_the_lines_of_the_log() @test => @pool()
{
    Messages messages;
    messages.text.tinit();
    debug::Log log = { .is_open = true };
    defer log.free();
    log.register_sink(&messages);

    log.at(ERROR, "water.glsl", 3, "It has no %s.", "end");
    log.at(ERROR, "water.glsl", 0, "Cannot read it.");

    test::eq(messages.text.str_view(), "water.glsl:3: It has no end.\nwater.glsl: Cannot read it.\n");
}

// --- Private API ---

module magic::tests::gems::filament @private;
import magic, filament::shaders;

fn void check_explained(String output, String expected) => @pool()
{
    // Two lines are near the form of a name.
    String material = "// This is old.\n// File 1 is noise.glsl.\n// File x is y\n"
        +++ "// File 2 is waves.glsl.\nmaterial {\n    name : shader,\n}\n";
    test::eq(shaders::explain(tmem, material, "Assets/water.glsl", output), expected);
}
