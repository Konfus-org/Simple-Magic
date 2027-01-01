<*
 The shader compiler: `shaders::try_translate` makes a material definition of Filament, and `compiler.cpp` compiles it.
 A release build does not have `compiler.cpp`.
*>
module filament @private;
import filament::shaders, filament_c, std::hash::fnv64a, magic;

// --- Private API ---

<*
 Gives the hash of each file that a compiled shader depends on, so that nobody has to give the compiler a new number.
 `deps.sh` has the version of Filament.

 @param [&in] compiler
*>
fn ulong compiler_version(graphics::ShaderCompiler* compiler)
{
    ulong version;
    $if build::HOT_RELOAD:
        version = hash_on(version, $embed("compiler.c3"));
        version = hash_on(version, $embed("compiler.cpp"));
        version = hash_on(version, $embed("deps.sh"));
        version = hash_on(version, $embed("shaders/translator.c3"));
        version = hash_on(version, $embed("shaders/tokens.c3"));
        version = hash_on(version, $embed("shaders/messages.c3"));
        version = hash_on(version, $embed("shaders/vertex.glsl"));
        version = hash_on(version, $embed("shaders/fragment.glsl"));
    $endif
    return version;
}

<* @param [in] source *>
fn ulong hash_on(ulong version, char[] source) => version * 31 + fnv64a::hash(source);

<* @param [&inout] compiler *>
fn graphics::CompiledShader compile_shader(
    graphics::ShaderCompiler* compiler,
    Allocator allocator,
    String path
) => @pool()
{
    Filament* self = compiler.backend;
    Messages messages;
    messages.text.tinit();
    debug::Log log = { .is_open = true }; // Not the log of the app, because the caller gets the messages.
    defer log.free();
    log.register_sink(&messages);
    String? material = shaders::try_translate(tmem, &self.app.files, &log, path);
    if (catch material) return { .error = messages.text.copy_str(allocator) };

    DString output;
    output.tinit();
    usz size;
    char* made = filament_c::compile_shader(self.state, material.ptr, material.len, &size, &add_line, &output);
    if (!made) return { .error = shaders::explain(allocator, material, path, output.str_view()) };

    defer filament_c::free_code(made);
    char[] code = alloc::new_array(allocator, char, (sz)size);
    code[..] = made[:size];
    return { .code = code };
}

<* @param [&inout] context : "a `DString`" *>
fn void add_line(void* context, CInt is_error, ZString message)
{
    ((DString*)context).appendf("%s\n", message);
}
