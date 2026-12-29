// A shallow pool: waves that bend the view of a tiled floor, the light that they gather on it, and foam at the edge.
#pragma lit

uniform Params {
    vec4 color; // Of the light that goes through a metre of water.
    float roughness;
    float speed;
    float height; // How steep the waves are.
    float depth; // In metres.
    float focus; // How much the waves bend the light on the floor.
    vec2 size; // Of the surface, in metres.
    float tile; // The metres of the floor that one picture covers.
} params;
uniform sampler2D floor_map;

#pragma fragment

float random(vec2 cell) {
    return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

// Soft bumps. Gives the height, from 0 to 1, and the slope along x and y.
vec3 noise(vec2 at) {
    vec2 cell = floor(at);
    vec2 f = fract(at);
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
    float a = random(cell);
    float b = random(cell + vec2(1.0, 0.0));
    float c = random(cell + vec2(0.0, 1.0));
    float d = random(cell + vec2(1.0, 1.0));
    float k = a - b - c + d;
    return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y, du * (vec2(b - a, c - a) + k * u.yx));
}

// The slope of the water at a place in metres. Each layer has smaller waves than the last one, and is turned, so that
// the squares of the noise do not show.
vec2 slope(vec2 at, float moment, int layers) {
    const mat2 turn = mat2(0.8, 0.6, -0.6, 0.8);
    mat2 turned = turn;
    vec2 sum = vec2(0.0);
    float size = 1.1;
    float weight = 1.0;
    for (int i = 0; i < layers; i++) {
        vec2 drift = vec2(0.5, 0.35) * moment * (1.0 + 0.3 * float(i));
        // Two that go in opposite directions make waves that change and do not only slide.
        sum += (noise(turned * at * size + drift).yz + noise(turned * at * size * 1.13 - drift + 7.3).yz) * turned * weight;
        turned = turn * turned;
        size *= 1.8;
        weight *= 0.6;
    }
    return sum * 0.7;
}

// The distance to the nearest of the points that move around, one in each square.
float distance_to_point(vec2 at, float moment) {
    vec2 cell = floor(at);
    float nearest = 8.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 other = cell + vec2(x, y);
            vec2 phase = 6.2831853 * vec2(random(other), random(other + 31.4));
            vec2 to_point = other + 0.5 + 0.4 * sin(moment + phase) - at;
            nearest = min(nearest, dot(to_point, to_point));
        }
    }
    return sqrt(nearest);
}

// The bright net that waves make on a floor. The lines are where the points are far away, and only the ones that two
// nets have in common stay, so they break and join as they move.
float caustic(vec2 at, float moment) {
    float one = distance_to_point(at * 1.7, moment * 1.1);
    float other = distance_to_point(at * 2.3 + 5.0, moment * -1.3);
    float line = min(one, other);
    return pow(line, 4.0) * 11.0;
}

void surface(inout Surface surface) {
    float moment = time * params.speed;
    vec2 at = surface.uv * params.size;
    vec2 waves = slope(at, moment, 5) * params.height;
    // The y of a texture goes down, and the y of the surface goes up.
    surface.normal = normalize(vec3(-waves.x, waves.y, 1.0));

    // The way of the view through the water to the floor. Only the large waves bend it, so that the floor stays clear.
    vec2 large = slope(at, moment, 2) * params.height;
    vec3 ray = refract(-normalize(surface.view), normalize(vec3(-large.x, large.y, 1.0)), 1.0 / 1.33);
    float way = params.depth / max(-ray.z, 0.2);
    vec2 on_floor = at + vec2(ray.x, -ray.y) * way;
    vec3 floor_color = texture(floor_map, on_floor / params.tile).rgb;
    vec3 through = pow(max(params.color.rgb, vec3(0.001)), vec3(way + params.depth));
    // The waves bend the net, and each color by a different amount.
    vec2 bend = slope(on_floor, moment, 2) * params.focus;
    vec3 light = vec3(
        caustic(on_floor + bend * 0.85, moment),
        caustic(on_floor + bend, moment),
        caustic(on_floor + bend * 1.15, moment)
    );
    surface.color = floor_color * through * (0.45 + light);

    // Foam along the edge, which moves in and out.
    vec2 from_edge = min(at, params.size - at);
    float bubbles = noise(at * 6.0 + moment * 0.4).x * 0.6 + noise(at * 17.0 - moment * 0.6).x * 0.4;
    float reach = 0.3 + 0.08 * sin(moment * 0.9 + at.x + at.y);
    float foam = smoothstep(0.0, 0.3, bubbles - min(from_edge.x, from_edge.y) / reach);
    surface.color = mix(surface.color, vec3(0.85, 0.92, 0.95), foam * 0.8);
    surface.roughness = mix(params.roughness, 0.7, foam);
}
