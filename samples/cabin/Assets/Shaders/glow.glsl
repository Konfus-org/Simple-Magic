// A thing that burns, such as a coal: the map says which places glow.
#include "pixel_art.glsl"

uniform Params { vec4 color; vec3 glow; float roughness; } params;
uniform sampler2D glow_map;

#pragma lit
#pragma fragment

void surface(inout Surface surface) {
    surface.color = params.color.rgb;
    surface.roughness = params.roughness;
    surface.emission = params.glow * pixel_of(glow_map, surface.uv).rgb;
}
