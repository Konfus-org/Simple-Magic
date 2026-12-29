<* The shader asset: a program for the GPU that says how a surface looks. *>
module magic::assets;

// --- Types ---

<*
 A program that a material can name. A `.glsl` file has it in GLSL, with names of Magic and of no renderer, so that each
 renderer can use the same file. The gem of the renderer compiles and loads it, and the core does not read it.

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
 - `#pragma transparent` is for a surface that uses its opacity.
 - The uniforms are one block and any number of `sampler2D`. A material sets them by name. A number in the block has a
   type such as `float`, `vec3` or `int`.
 - A texture with the name `normal_map` gives its numbers as the file has them. Each other one gives linear light.
 - `time` is the time in seconds that the renderer runs.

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
 - `vec3 emission`, the light that the surface gives. 1 is as bright as the screen can be. The default is 0.

 The space of the surface has +X to the right in the texture, +Y up in the texture and +Z out of the surface, as a
 normal map has it. So `surface.normal = texture(normal_map, surface.uv).xyz * 2.0 - 1.0` reads one.
*>
struct Shader
{
    char[] code; // What the renderer gives to the GPU. Owned.
}
