// A surface with a pixel picture, and with the ambient occlusion, the roughness and the metal of each place in a map.
#include "pixel_art.glsl"

uniform Params { vec4 color; float metallic, roughness; } params;
uniform sampler2D color_map;
uniform sampler2D normal_map;
uniform sampler2D orm_map; // Red is the ambient occlusion, green is the roughness and blue is the metal.

#pragma lit
#pragma fragment

void surface(inout Surface surface) {
    vec3 orm = pixel_of(orm_map, surface.uv).rgb;
    surface.color = pixel_of(color_map, surface.uv).rgb * params.color.rgb * orm.r;
    surface.normal = pixel_of(normal_map, surface.uv).xyz * 2.0 - 1.0;
    surface.roughness = params.roughness * orm.g;
    surface.metallic = params.metallic * orm.b;
}
