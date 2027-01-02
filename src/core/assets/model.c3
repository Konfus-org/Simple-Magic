<* The model asset: the meshes of a thing in the world. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* An index of a mesh is past its vertices, or the indices are not triangles. *>
excuse BAD_MESH;

// --- Types ---

<*
 The meshes of one file, in the space of the engine: +X right, +Y up, +Z forward, in metres. The front of a triangle is
 the side from which its vertices go clockwise.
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
fn assets::Serializer model_serializer() => json_serializer{Model}();

<*
 Frees the meshes of a model, for the serializer of a gem.

 @param [&inout] registry
 @param [&inout] model
*>
fn void unload_model(assets::Registry* registry, assets::Model* model)
{
    free_meshes(registry.allocator, model.meshes);
    model.meshes = {};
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

$assert assets::Vertex::size == 32 : "A renderer gives the vertices to the GPU as they are.";
