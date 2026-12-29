// The ground: its pictures go over it from above.
uniform Params { vec4 color; float roughness; } params;
uniform sampler2D color_map;
uniform sampler2D normal_map;
uniform sampler2D orm_map;

#pragma lit
#pragma fragment

void surface(inout Surface surface) {
    vec3 orm = texture(orm_map, surface.uv).rgb;
    surface.color = texture(color_map, surface.uv).rgb * params.color.rgb * orm.r;
    surface.normal = texture(normal_map, surface.uv).xyz * 2.0 - 1.0;
    surface.roughness = params.roughness * orm.g;
}
