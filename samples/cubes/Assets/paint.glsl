// The paint of a car: small bright flakes below a clear layer.
#pragma lit
#pragma clear_coat

uniform Params {
    vec4 color;
    float flake_size; // In metres.
} params;

#pragma fragment

vec3 random(vec3 seed) {
    vec3 mixed = vec3(
        dot(seed, vec3(127.1, 311.7, 74.7)),
        dot(seed, vec3(269.5, 183.3, 246.1)),
        dot(seed, vec3(113.5, 271.9, 124.6))
    );
    return fract(sin(mixed) * 43758.5453);
}

void surface(inout Surface surface) {
    vec3 at = surface.position / params.flake_size;
    vec3 flake = random(floor(at)) - 0.5;
    // Flakes that are smaller than a pixel would flicker.
    vec3 size = fwidth(at);
    flake *= 1.0 - smoothstep(0.3, 2.0, max(size.x, max(size.y, size.z)));
    surface.normal = vec3(flake.xy * 0.15, 1.0);
    surface.color = params.color.rgb * (1.0 + 0.5 * flake.z);
    surface.metallic = 0.5;
    surface.roughness = 0.4;
    surface.clear_coat_roughness = 0.03;
}
