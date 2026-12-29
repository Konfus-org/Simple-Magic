<*
 The loader of the `.shader` files. Such a file is a material definition of Filament, which has GLSL in it:
 https://google.github.io/filament/Materials.html. `build.sh` compiles the ones of a sample.

     material {
         name : water,
         parameters : [ { type : float, name : speed }, { type : sampler2d, name : floor } ],
         requires : [ uv0 ],
         shadingModel : lit
     }

     fragment {
         void material(inout MaterialInputs material) {
             prepareMaterial(material);
             float wave = sin(getUV0().x * 40.0 + getUserTime().x * materialParams.speed);
             material.baseColor = texture(materialParams_floor, getUV0()) * (0.9 + 0.1 * wave);
             material.roughness = 0.1;
         }
     }

 The space of a shader is the one of Filament, whose +Z is the -Z of the engine.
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
    // The cache makes sure that Filament can use the code, because that needs the GPU.
    shader.code = alloc::new_array(source.registry.allocator, char, source.data.len);
    shader.code[..] = source.data[..];
}

<*
 @param [&in] registry
 @param [&inout] shader
*>
fn void free_shader(assets::Registry* registry, assets::Shader* shader)
{
    alloc::free(registry.allocator, shader.code);
}
