<* The material asset: how a surface looks. *>
module magic::assets;
import std::encoding::json, magic;

// --- Constants and faults ---

<* The value of each field that a `.material` file leaves out. *>
const assets::Material DEFAULT_MATERIAL = { .color = { 1, 1, 1, 1 }, .roughness = 1 };

// --- Types ---

<* How a surface looks. A `.material` file has its fields in JSON, such as `{ "color": [1, 0, 0, 1] }` for red. *>
struct Material
{
    maths::Vector4 color; // Red, green, blue and alpha, from 0 to 1, with linear light.
    // The colour at each place of the surface, which `color` multiplies. In a file, the id of the texture. The material
    // is a user of it. The id 0 is for a surface of one colour.
    assets::Handle{assets::Texture} color_map;
    float metallic; // 0 for a material such as wood, and 1 for a metal.
    float roughness; // 0 for a mirror, and 1 for a surface with no reflection.
}

// --- Public API ---

<* Makes the loader of `.material` files, which each app has. *>
fn assets::Loader material_loader()
{
    return loader{Material}({ "material" }, &try_load_material, &free_material);
}

// --- Private API ---

module magic::assets @private;
import std::encoding::json, magic;

<* The fields of a `.material` file. Null for a field that the file leaves out. *>
struct MaterialFile @private
{
    maths::Vector4* color; // Not owned.
    ulong* color_map; // Not owned.
    float* metallic; // Not owned.
    float* roughness; // Not owned.
}

<*
 @param [&in] source
 @param [&inout] material
*>
fn void? try_load_material(assets::Source* source, assets::Material* material) => @pool()
{
    assets::MaterialFile file = json::unmarshal(tmem, (String)source.data, assets::MaterialFile)!;
    *material = DEFAULT_MATERIAL;
    if (file.color) material.color = *file.color;
    if (file.metallic) material.metallic = *file.metallic;
    if (file.roughness) material.roughness = *file.roughness;
    if (file.color_map) material.color_map = { *file.color_map };
    if (material.color_map.id) assets::try_load(source.registry, material.color_map)!;
}

<*
 @param [&inout] registry
 @param [&in] material
*>
fn void free_material(assets::Registry* registry, assets::Material* material)
{
    if (material.color_map.id) assets::unload(registry, material.color_map);
}
