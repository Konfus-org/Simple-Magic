<*
 The loader of the `.glsl` files, which have the format of `assets::Shader`. `deps.sh` makes a material definition of
 Filament from each one with `tools/glsl_to_mat`, and compiles it: https://google.github.io/filament/Materials.html.
 The loader gets the result.
*>
module filament @private;
import magic;

// --- Private API ---

<*
 @param [&in] source
 @param [&inout] shader
*>
fn void? try_load_shader(assets::Source* source, assets::Shader* shader)
{
    // `upload_shader` makes sure that Filament can use the code, because that needs the GPU.
    shader.code = alloc::new_array(source.registry.allocator, char, source.data.len);
    shader.code[..] = source.data[..];
}

<*
 @param [&in] registry
 @param [&inout] shader
*>
fn void unload_shader(assets::Registry* registry, assets::Shader* shader)
{
    alloc::free(registry.allocator, shader.code);
}
