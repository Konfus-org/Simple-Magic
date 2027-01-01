<* The model asset: the meshes of a thing in the world. *>
module magic::assets;
import magic;

// --- Constants and faults ---

<* An index of a mesh is past its vertices, the indices are not triangles, or the levels are not in their order. *>
excuse BAD_MESH;

// --- Types ---

<*
 The meshes of one file, in the space of the engine: +X right, +Y up, +Z forward, in metres. The front of a triangle is
 the side from which its vertices go clockwise. A `.model` file has its fields in JSON.
*>
struct Model
{
    assets::Mesh[] meshes; // Owned.
    assets::ModelLevel[] levels; // The simpler versions, from the largest `size` to the smallest. Owned.
}

<*
 A version of a model with fewer triangles, for an entity that is small in the picture. The gem `lod` makes the levels
 when the model bakes, and chooses the one that an entity shows.
*>
struct ModelLevel
{
    float size; // An entity that takes less than this part of the height of the window has this level.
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
    return json_loader{Model}();
}

<*
 Makes sure that a renderer can draw each mesh.

 @param [&in] self
 @return? BAD_MESH
*>
fn void? Model.try_check(&self)
{
    foreach (&mesh : self.meshes) mesh.try_check()!;
    float last = float::inf;
    foreach (&level : self.levels)
    {
        if (!(level.size > 0 && level.size < last)) return BAD_MESH~;
        last = level.size;
        foreach (&mesh : level.meshes) mesh.try_check()!;
    }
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
import magic;

$assert assets::Vertex::size == 32 : "A renderer gives the vertices to the GPU as they are.";
