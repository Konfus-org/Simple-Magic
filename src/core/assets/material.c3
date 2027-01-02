<* The material asset: how a surface looks. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* A value of a material does not have 1 to 4 numbers. *>
excuse BAD_SHADER_VALUE;

<* The value of each field that a `.material` file leaves out. *>
const assets::Material DEFAULT_MATERIAL = { .color = { 1, 1, 1, 1 }, .roughness = 1 };

// --- Types ---

<*
 How a surface looks. A `.material` file has its fields in JSON, such as `{ "color": [1, 0, 0, 1] }` for red.

 A material can name a shader, and give a value or a texture to each parameter of it:

     { "shader": 140, "values": { "speed": 2, "tint": [0, 0.4, 0.6] }, "textures": { "floor_map": 130 } }

 A shader that has a parameter with the name `color`, `color_map`, `normal_map`, `metallic` or `roughness` also gets
 that field.
*>
struct Material
{
    maths::Vector4 color; // Red, green, blue and alpha, from 0 to 1, with linear light.
    // The colour at each place of the surface, which `color` multiplies. The id 0 is for a surface of one colour.
    assets::Handle{assets::Texture} color_map;
    // The direction of the surface at each place, for small bumps. Red is to the right in the picture, green is up in
    // the picture and blue is out of the surface, as OpenGL and glTF have it. The id 0 is for a flat surface.
    assets::Handle{assets::Texture} normal_map;
    float metallic; // 0 for a material such as wood, and 1 for a metal.
    float roughness; // 0 for a mirror, and 1 for a surface with no reflection.
    assets::Handle{assets::Shader} shader; // The id 0 is for the one in `src/core/resources`.
    assets::ShaderValue[] values; // Owned.
    assets::ShaderTexture[] textures; // Owned.
}

<* The numbers for one parameter of a shader. *>
struct ShaderValue
{
    String name; // Of the parameter. Owned.
    float[] numbers; // 1 to 4, as many as the parameter has. Owned.
}

<* The texture for one parameter of a shader. *>
struct ShaderTexture
{
    String name; // Of the parameter. Owned.
    assets::Handle{assets::Texture} texture;
}

// --- Public API ---

<* Makes the serializer of `.material` files, which each app has. *>
fn assets::Serializer material_serializer()
{
    return json_serializer{Material}(&DEFAULT_MATERIAL);
}

<*
 @param [&in] self
 @return? BAD_SHADER_VALUE
*>
fn void? Material.try_check(&self)
{
    foreach (value : self.values)
    {
        if (!value.numbers.len || value.numbers.len > 4) return BAD_SHADER_VALUE~;
    }
}
