// The contract of src/core/assets/shader.c3 for the pixels, on top of Filament. glsl_to_mat.awk puts it before the shader.
struct Surface {
    highp vec2 uv;
    highp vec3 position;
    vec3 view;
    vec3 normal;
    vec3 color;
    float opacity;
    float metallic;
    float roughness;
    vec3 emission;
};

highp float time;

void surface(inout Surface surface);

void material(inout MaterialInputs material) {
    time = getUserTime().x;
    Surface made;
    made.uv = getUV0();
    // The +Z of Filament is the -Z of Magic.
    made.position = getUserWorldPosition() * vec3(1.0, 1.0, -1.0);
    mat3 frame = getWorldTangentFrame();
    vec3 view = getWorldViewVector();
    made.view = vec3(
        dot(view, normalize(frame[0])),
        dot(view, normalize(frame[1])),
        dot(view, normalize(frame[2]))
    );
    made.normal = vec3(0.0, 0.0, 1.0);
    made.color = vec3(1.0);
    made.opacity = 1.0;
    made.metallic = 0.0;
    made.roughness = 1.0;
    made.emission = vec3(0.0);
    surface(made);

    // Also for an unlit surface: Filament has the tangents only for a material that sets its normal.
    material.normal = normalize(made.normal);
    prepareMaterial(material);
#if !defined(SHADING_MODEL_UNLIT)
    material.metallic = made.metallic;
    material.roughness = made.roughness;
#endif
    material.baseColor = vec4(made.color, 1.0);
#if defined(BLEND_MODE_FADE)
    material.baseColor = vec4(made.color, 1.0) * made.opacity;
#endif
    // The 0 keeps the exposure out of it, so 1 is as bright as the screen can be.
    material.emissive = vec4(made.emission, 0.0);
}
