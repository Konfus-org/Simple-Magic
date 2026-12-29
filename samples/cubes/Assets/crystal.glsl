// A solid block of coloured glass.
#pragma lit
#pragma refraction

uniform Params {
    vec4 color; // Of the light that goes through a metre.
    float roughness;
    float thickness; // In metres.
} params;

#pragma fragment

void surface(inout Surface surface) {
    surface.absorption = -log(max(params.color.rgb, vec3(0.001)));
    surface.thickness = params.thickness;
    surface.roughness = params.roughness;
}
