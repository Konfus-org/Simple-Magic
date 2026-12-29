// The contract of src/core/assets/shader.c3 for the corners, on top of Filament. glsl_to_mat.awk puts it before the shader.
struct Vertex {
    highp vec3 position;
    vec3 normal;
    highp vec2 uv;
};

highp float time;

void vertex(inout Vertex vertex);

void materialVertex(inout MaterialVertexInputs material) {
    // The +Z of Filament is the -Z of Magic.
    const vec3 turn = vec3(1.0, 1.0, -1.0);
    time = getUserTime().x;
    highp vec3 start = mulMat4x4Float3(getUserWorldFromWorldMatrix(), material.worldPosition.xyz).xyz * turn;
    Vertex made;
    made.position = start;
    made.normal = normalize(material.worldNormal) * turn;
    made.uv = material.uv0;
    vertex(made);

    material.worldPosition.xyz += (made.position - start) * turn;
    material.worldNormal = normalize(made.normal) * turn;
    material.uv0 = made.uv;
}
