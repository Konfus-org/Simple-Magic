<* The model asset: the meshes of a thing in the world. *>
module magic::assets;
import std::encoding::json, magic;

// --- Constants and faults ---

<* An index of a mesh is past its vertices, or the indices are not triangles. *>
excuse BAD_MESH;

// --- Types ---

<*
 The meshes of one file, in the space of the engine: +X right, +Y up, +Z forward, in metres. The front of a triangle is
 the side from which its vertices go clockwise. A `.model` file has its fields in JSON.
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

<* Makes the loader of `.model` files, which each app has. *>
fn assets::Loader model_loader()
{
    return loader{Model}({ "model" }, &try_load_model, &free_model);
}

<*
 Makes sure that a renderer can draw the mesh. A loader calls it, because a bad index makes the GPU read other memory.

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

// --- Private API ---

module magic::assets @private;
import std::encoding::json, magic;

$assert assets::Vertex::size == 32 : "A renderer gives the vertices to the GPU as they are.";

<*
 @param [&in] source
 @param [&inout] model
*>
fn void? try_load_model(assets::Source* source, assets::Model* model)
{
    *model = json::unmarshal(source.registry.allocator, (String)source.data, assets::Model)!;
    defer catch free_model(source.registry, model);
    foreach (&mesh : model.meshes) mesh.try_check()!;
}

<*
 @param [&in] registry
 @param [&inout] model
*>
fn void free_model(assets::Registry* registry, assets::Model* model)
{
    free_json{assets::Model}(registry, model);
}
