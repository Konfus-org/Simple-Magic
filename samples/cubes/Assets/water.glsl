// Water with small waves over a floor.
#pragma lit

uniform Params {
    vec4 color;
    float roughness;
    float speed;
    float height;
} params;
uniform sampler2D floor_map;

#pragma fragment

// The slope of a few waves that go in different directions.
vec2 slope(vec2 at, float moment) {
    vec2 sum = vec2(0.0);
    vec2 direction = vec2(1.0, 0.3);
    float size = 9.0;
    for (int i = 0; i < 4; i++) {
        sum += direction * cos(dot(at, direction) * size + moment * (1.0 + 0.4 * float(i)));
        direction = vec2(-direction.y, direction.x) * 0.8 + direction * 0.5;
        size *= 1.7;
    }
    return sum;
}

void surface(inout Surface surface) {
    vec2 waves = slope(surface.uv * 4.0, time * params.speed) * params.height;
    surface.normal = vec3(-waves, 1.0);
    // The waves bend the light, so the floor moves with them.
    vec3 floor_color = texture(floor_map, surface.uv * 3.0 + waves * 0.1).rgb;
    surface.color = mix(floor_color * params.color.rgb, params.color.rgb, params.color.a);
    surface.roughness = params.roughness;
}
