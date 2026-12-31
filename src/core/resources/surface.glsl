// The look of a material that names no shader. opaque.glsl and transparent.glsl include it, and the gem of each
// renderer compiles those two and placeholder.glsl. The uniforms have the names of the fields of `assets::Material`.
uniform Params { vec4 color; float metallic; float roughness; } params;
uniform sampler2D color_map;
uniform sampler2D normal_map;

#pragma fragment
void surface(inout Surface surface)
{
    vec4 color = texture(color_map, surface.uv) * params.color;
    surface.normal = texture(normal_map, surface.uv).xyz * 2.0 - 1.0;
    surface.color = color.rgb;
    surface.opacity = color.a;
    surface.metallic = params.metallic;
    surface.roughness = params.roughness;
}
