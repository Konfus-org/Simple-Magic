<* The shader asset: a program for the GPU that says how a surface looks. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* The shader did not compile. The log says why. *>
excuse BAD_SHADER;

// --- Types ---

<*
 A program that a material can name. A `.glsl` file has it in GLSL, with names of Magic and of no renderer, so that each
 renderer can use the same file. The build bakes the file: it compiles the text.

     #pragma lit

     uniform Params { float speed; float height; } params;
     uniform sampler2D floor_map;

     #pragma vertex
     void vertex(inout Vertex vertex)
     {
         vertex.position.y += sin(vertex.position.x + time * params.speed) * params.height;
     }

     #pragma fragment
     void surface(inout Surface surface)
     {
         surface.color = texture(floor_map, surface.uv).rgb;
         surface.roughness = 0.1;
     }

 What comes before the first part is for both parts. The part `vertex` runs for each corner of a triangle, and a shader
 can leave it out. The part `fragment` runs for each pixel.

 - `#pragma lit` is for a surface with light on it, and `#pragma unlit` for one that has only its color. The default is
   `lit`.
 - `#pragma cloth` is in place of `lit`, for a surface with fine fibres.
 - `#pragma transparent` is for a surface that uses its opacity.
 - `#pragma cutout` is for a surface with holes, such as a leaf. A place with an opacity of less than 0.5 is a hole.
 - `#pragma two_sided` shows the back of each triangle too, with the light that comes to that side.
 - `#pragma clear_coat` adds a clear layer on top, as on the paint of a car. It is for a `lit` surface.
 - `#pragma refraction` shows what is behind the surface, bent as by glass or water. It is for a `lit` surface that is
   not `transparent`. It does not show a different surface with refraction.
 - The uniforms are one block and any number of `sampler2D`. A material sets them by name. A number in the block has a
   type such as `float`, `vec3` or `int`.
 - A texture with the name `normal_map` gives its numbers as the file has them. Each other one gives linear light.
 - `time` is the time in seconds that the renderer runs.
 - An argument of a macro cannot be the name of a field if the shader also has that name for a uniform, for a global
   or, in capital letters, for a local variable.
 - `#include "noise.glsl"` puts in the text of a file beside the shader. Such a file has no meta file.

 The fields of `Vertex`, which the function changes:

 - `vec3 position`, in the world, in metres.
 - `vec3 normal`, in the world, of length 1.
 - `vec2 uv`, the place in a texture. 0, 0 is the top left corner.

 The fields of `Surface` that say where the pixel is:

 - `vec2 uv`, the place in a texture.
 - `vec3 position`, in the world, in metres.
 - `vec3 view`, the direction to the camera, in the space of the surface.

 The fields of `Surface` that the function sets:

 - `vec3 normal`, in the space of the surface. The default is 0, 0, 1.
 - `vec3 color`, with linear light. The default is white.
 - `float opacity`, from 0 to 1. The default is 1.
 - `float metallic`, from 0 to 1. The default is 0.
 - `float roughness`, from 0 to 1. The default is 1.
 - `vec3 emission`, the light that the surface gives. 1 is a little brighter than a white
   surface in the sun of a clear day. The default is 0.

 The fields of `Surface` that only a shader with their pragma uses:

 - `cloth`: `vec3 sheen_color`, the light on the fibres at a low angle, and `vec3 subsurface_color`, the light that goes
   through the cloth. The defaults are white and 0. A cloth has no `metallic`.
 - `clear_coat`: `float clear_coat`, from 0 to 1, and `float clear_coat_roughness`. The defaults are 1 and 0.
 - `refraction`: `float transmission`, how much of the light goes through, `float refraction_index`,
   `float thickness`, in metres, and `vec3 absorption`, how much of each color goes away in a metre. The defaults are
   1, 1.5, 0.5 and 0.

 The space of the surface has +X to the right in the texture, +Y up in the texture and +Z out of the surface, as a
 normal map has it. So `surface.normal = texture(normal_map, surface.uv).xyz * 2.0 - 1.0` reads one.
*>
struct Shader
{
    char[] code; // What the renderer gives to the GPU. Owned.
}

// --- Public API ---

<* Makes the serializer of `.shader` files, which the baker makes of `.glsl` files. Each app has it. *>
fn assets::Serializer shader_serializer() => serializer{Shader}({ "shader", "glsl" }, &try_load_shader, &unload_shader);

<* Makes the baker that compiles each shader. Each app has it. *>
fn assets::Baker shader_baker() => baker{Shader}(&try_compile_shader);

<*
 Writes a `.shader` file.

 @param [&in] self
 @param [&inout] out
*>
fn void Shader.save(&self, DString* out) => out.append((String)self.code);

// --- Private API ---

module magic::assets @private;
import magic;

<*
 @param [&in] source
 @param [&inout] shader
 @return? BAD_SHADER
*>
fn void? try_load_shader(assets::Source* source, assets::Shader* shader)
{
    if (!build::CAN_BAKE && source.path.ends_with(".glsl"))
    {
        source.registry.log.error("'%s' is not baked, and a release cannot do it.", source.path);
        return BAD_SHADER~;
    }
    shader.code = alloc::new_array(source.registry.allocator, char, source.data.len);
    shader.code[..] = source.data[..];
}

<*
 @param [&inout] registry
 @param [&inout] shader
*>
fn void unload_shader(assets::Registry* registry, assets::Shader* shader)
{
    alloc::free(registry.allocator, shader.code);
}

<*
 @param [&inout] bake
 @param [&inout] shader
 @return? BAD_SHADER
*>
fn void? try_compile_shader(assets::Bake* bake, assets::Shader* shader)
{
    assets::Registry* registry = bake.source.registry;
    graphics::ShaderCompiler* compiler = registry.shader_compiler;
    if (!compiler)
    {
        registry.log.error("'%s' is not compiled, and there is no shader compiler.", bake.source.path);
        return BAD_SHADER~;
    }
    graphics::CompiledShader made = compiler.api.compile_shader(compiler, registry.allocator, bake.source.path);
    if (made.code.len)
    {
        alloc::free(registry.allocator, shader.code);
        shader.code = made.code;
        return;
    }
    foreach (line : made.error.tsplit("\n")) if (line.len) registry.log.error("%s", line);
    made.error.free(registry.allocator);
    return BAD_SHADER~;
}
