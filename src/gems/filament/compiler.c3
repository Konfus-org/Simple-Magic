<*
 The shader compiler: `shaders::try_translate` makes a material definition of Filament, and `compiler.cpp` compiles it.
 A release build does not have `compiler.cpp`.
*>
module filament @private;
import filament::shaders, filament_c, magic;

// --- Private API ---

<*
 The baker of the shaders. It gives the path to the translator and not the text, because a shader can include the files
 beside it. The app waits for it.

 @param [&inout] bake
 @param [&inout] shader
 @return? shaders::BAD_SHADER
*>
fn void? try_compile_shader(assets::Bake* bake, assets::Shader* shader) => @pool()
{
    Filament* self = bake.state;
    assets::Registry* registry = bake.source.registry;
    String path = bake.source.path;
    Messages messages;
    messages.text.tinit();
    debug::Log log = { .is_open = true }; // Not the log of the app, so that each mistake gets one line there.
    defer log.free();
    log.register_sink(&messages);
    String? material = shaders::try_translate(tmem, registry.files, &log, path);
    if (catch material)
    {
        log_lines(registry.log, messages.text.str_view());
        return shaders::BAD_SHADER~;
    }

    DString output;
    output.tinit();
    usz size;
    char* made = filament_c::compile_shader(self.state, material.ptr, material.len, &size, &add_line, &output);
    if (!made)
    {
        log_lines(registry.log, shaders::explain(tmem, material, path, output.str_view()));
        return shaders::BAD_SHADER~;
    }

    defer filament_c::free_code(made);
    alloc::free(registry.allocator, shader.code);
    shader.code = alloc::new_array(registry.allocator, char, (sz)size);
    shader.code[..] = made[:size];
}

<* @param [&inout] log *>
fn void log_lines(debug::Log* log, String text)
{
    foreach (line : text.tsplit("\n")) if (line.len) log.error("%s", line);
}

<* @param [&inout] context : "a `DString`" *>
fn void add_line(void* context, CInt is_error, ZString message)
{
    ((DString*)context).appendf("%s\n", message);
}
