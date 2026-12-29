// A cloth with threads that go over and under each other.
#pragma cloth

uniform Params {
    vec4 color;
    vec3 sheen;
    float threads; // Along one side of the texture.
} params;

#pragma fragment

void surface(inout Surface surface) {
    vec2 at = surface.uv * params.threads;
    vec2 inside = fract(at) * 2.0 - 1.0;
    bool is_across = mod(floor(at.x) + floor(at.y), 2.0) < 1.0;
    // Each thread is round, so its sides look away from its middle.
    vec2 slope = is_across ? vec2(0.0, -inside.y) : vec2(inside.x, 0.0);
    // Threads that are smaller than a pixel would flicker.
    float detail = 1.0 - smoothstep(0.2, 0.6, max(fwidth(at.x), fwidth(at.y)));
    surface.normal = vec3(slope * 0.7 * detail, 1.0);
    surface.color = params.color.rgb * mix(0.85, 1.0 - 0.4 * dot(slope, slope), detail);
    surface.sheen_color = params.sheen;
    surface.subsurface_color = params.color.rgb * 0.1;
    surface.roughness = 0.8;
}
