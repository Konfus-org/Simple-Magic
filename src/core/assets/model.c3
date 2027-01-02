<* The model asset: the meshes of a thing in the world. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* An index of a mesh is past its vertices, or the indices are not triangles. *>
excuse BAD_MESH;

// --- Types ---

<*
 The meshes of one file, in the space of the engine: +X right, +Y up, +Z forward, in metres. The front of a triangle is
 the side from which its vertices go clockwise. A `.model` file has its fields in JSON, or is what
 `Model.save` gives.
*>
struct Model
{
    assets::Mesh[] meshes; // Owned.
}

<* The triangles of a model that one material covers. *>
struct Mesh
{
    assets::Vertex[] vertices; // Owned.
    uint[] indices; // Three for each triangle. Owned.
    uint material_slot; // The place of the material in the entity that draws the model.
}

<* A corner of a triangle. A renderer can give it to the GPU as it is. *>
struct Vertex
{
    maths::Vector3 position;
    maths::Vector3 normal; // Of length 1.
    maths::Vector2 uv; // The place in a texture. 0, 0 is the top left corner.
}

// --- Public API ---

<* Makes the serializer of `.model` files, which each app has. *>
fn assets::Serializer model_serializer() => serializer{Model}({ "model" }, &try_load_model, &unload_model);

<*
 Frees the meshes of a model. Each serializer of a model can use it.

 @param [&inout] registry
 @param [&inout] model
*>
fn void unload_model(assets::Registry* registry, assets::Model* model)
{
    free_meshes(registry.allocator, model.meshes);
    model.meshes = {};
}

<*
 Writes a `.model` file as bytes, because JSON is slow for a large model.

 @param [&in] self
 @param [&inout] out
*>
fn void Model.save(&self, DString* out)
{
    out.append(MODEL_MARK);
    append_bytes(out, &&(uint)self.meshes.len, uint::size);
    foreach (&mesh : self.meshes)
    {
        uint[3] head = { (uint)mesh.vertices.len, (uint)mesh.indices.len, mesh.material_slot };
        append_bytes(out, &head, uint[3]::size);
        append_bytes(out, mesh.vertices.ptr, mesh.vertices.len * assets::Vertex::size);
        append_bytes(out, mesh.indices.ptr, mesh.indices.len * uint::size);
    }
}

<*
 Makes sure that a renderer can draw each mesh.

 @param [&in] self
 @return? BAD_MESH
*>
fn void? Model.try_check(&self)
{
    foreach (&mesh : self.meshes) mesh.try_check()!;
}

<*
 Makes sure that a renderer can draw the mesh. A serializer calls it, because a bad index makes the GPU read other
 memory.

 @param [&in] self
 @return? BAD_MESH
*>
fn void? Mesh.try_check(&self)
{
    if (self.indices.len % 3) return BAD_MESH~;
    foreach (index : self.indices)
    {
        if (index >= self.vertices.len) return BAD_MESH~;
    }
}

<* @param [in] meshes : "with all that they own from `allocator`" *>
fn void free_meshes(Allocator allocator, assets::Mesh[] meshes)
{
    foreach (mesh : meshes)
    {
        alloc::free(allocator, mesh.vertices);
        alloc::free(allocator, mesh.indices);
    }
    alloc::free(allocator, meshes);
}

// --- Private API ---

module magic::assets @private;
import std::core::dstring, std::encoding, magic;

$assert assets::Vertex::size == 32 : "A renderer gives the vertices to the GPU as they are.";

<* The start of a model as bytes. No JSON starts like this. *>
const String MODEL_MARK = "Magic model 1\n";

<*
 @param [&inout] out
 @param [in] data
*>
fn void append_bytes(DString* out, void* data, sz size) => out.append((String)((char*)data)[:size]);

<*
 @param [&in] source
 @param [&inout] model
 @return? encoding::MALFORMED_DATA, BAD_MESH
*>
fn void? try_load_model(assets::Source* source, assets::Model* model)
{
    String data = (String)source.data;
    if (!data.starts_with(MODEL_MARK)) return try_load_json{Model}(source, model);

    Allocator allocator = source.registry.allocator;
    defer catch unload_model(source.registry, model);
    char[] rest = source.data[MODEL_MARK.len..];
    uint count;
    try_take_bytes(&rest, &count, uint::size)!;
    if (count > rest.len / uint[3]::size) return encoding::MALFORMED_DATA~; // Before it gets the memory.
    model.meshes = alloc::new_array(allocator, assets::Mesh, count);
    foreach (&mesh : model.meshes)
    {
        uint[3] head;
        try_take_bytes(&rest, &head, uint[3]::size)!;
        usz size = (usz)head[0] * assets::Vertex::size + (usz)head[1] * uint::size;
        if (size > rest.len) return encoding::MALFORMED_DATA~;
        mesh.vertices = alloc::new_array(allocator, assets::Vertex, head[0]);
        mesh.indices = alloc::new_array(allocator, uint, head[1]);
        mesh.material_slot = head[2];
        try_take_bytes(&rest, mesh.vertices.ptr, mesh.vertices.len * assets::Vertex::size)!;
        try_take_bytes(&rest, mesh.indices.ptr, mesh.indices.len * uint::size)!;
    }
    model.try_check()!;
}

<*
 Copies the first bytes of `data` to `out`, and takes them away from there.

 @param [&inout] data
 @param [out] out
*>
fn void? try_take_bytes(char[]* data, void* out, sz size)
{
    if (size > (sz)data.len) return encoding::MALFORMED_DATA~;
    if (size) mem::copy(out, data.ptr, size);
    *data = (*data)[size..];
}
