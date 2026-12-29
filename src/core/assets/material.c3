<* The material asset: how a surface looks. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* The value of each field that a `.material` file leaves out. *>
const assets::Material DEFAULT_MATERIAL = { .color = { 1, 1, 1, 1 }, .roughness = 1 };

// --- Types ---

<* How a surface looks. A `.material` file has its fields in JSON, such as `{ "color": [1, 0, 0, 1] }` for red. *>
struct Material
{
    maths::Vector4 color; // Red, green, blue and alpha, from 0 to 1, with linear light.
    // The colour at each place of the surface, which `color` multiplies. The id 0 is for a surface of one colour.
    assets::Handle{assets::Texture} color_map;
    float metallic; // 0 for a material such as wood, and 1 for a metal.
    float roughness; // 0 for a mirror, and 1 for a surface with no reflection.
}

// --- Public API ---

<* Makes the loader of `.material` files, which each app has. *>
fn assets::Loader material_loader()
{
    return json_loader{Material}(&DEFAULT_MATERIAL);
}
