// Leaves and needles: flat cards with the holes of their picture.
uniform Params { vec4 color; float roughness; } params;
uniform sampler2D color_map;
uniform sampler2D normal_map;

#pragma lit
#pragma cutout
#pragma two_sided
#pragma fragment

void surface(inout Surface surface) {
    vec4 color = texture(color_map, surface.uv) * params.color;
    surface.color = color.rgb;
    surface.opacity = color.a;
    surface.normal = texture(normal_map, surface.uv).xyz * 2.0 - 1.0;
    surface.roughness = params.roughness;
}
