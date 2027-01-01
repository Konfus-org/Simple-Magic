<*
 The baked form of a model, which each loader of a model format shares: the numbers of `assets::Model` one after the
 other, so that an app copies them and reads no format of a different program.
*>
module magic::assets;
import std::hash::fnv64a, magic;

// --- Public API ---

<*
 Adds the levels to a model that has none, and gives its baked form. The `BakeFn` of a model format calls it.

 @param [&in] source
 @param [&in] model : "what the file has"
 @return "for `try_load_baked_model`; from `allocator`"
*>
fn char[] bake_model(assets::Source* source, Allocator allocator, assets::Model* model) => @pool()
{
    assets::Model baked = *model;
    assets::Simplifier* simplifier = source.registry.simplifier;
    if (!baked.levels.len && simplifier) baked.levels = simplifier.api.make_levels(simplifier, tmem, model);

    ModelWriter writer;
    writer.write(&baked); // It only counts, because there is no memory yet.
    writer = { .data = alloc::new_array(allocator, char, writer.size) };
    writer.write(&baked);
    return writer.data;
}

<*
 Gives the hash of the files that say what the baked form is. A loader that uses `bake_model` adds it to its
 `bake_version`, so that the models bake again after a change of the form. A release bakes nothing, so it gives 0.
*>
fn ulong baked_model_version()
{
    $if build::HOT_RELOAD:
        return fnv64a::hash($embed("baked_model.c3")) * 31 + fnv64a::hash($embed("model.c3"));
    $else
        return 0;
    $endif
}

<*
 The `LoadFn` for what `bake_model` gives.

 @param [&in] source
 @param [&inout] model
 @return? BAD_MESH
*>
fn void? try_load_baked_model(assets::Source* source, assets::Model* model)
{
    Allocator allocator = source.registry.allocator;
    defer catch unload_model(source.registry, model);
    ModelReader reader = { source.data };
    model.meshes = reader.try_read_meshes(allocator)!;
    model.levels = alloc::new_array(allocator, assets::ModelLevel, reader.try_read_count(float::size)!);
    foreach (&level : model.levels)
    {
        reader.try_read(&level.size, float::size)!;
        level.meshes = reader.try_read_meshes(allocator)!;
    }
    model.try_check()!;
}

<*
 The `UnloadFn` of a model.

 @param [&in] registry
 @param [&inout] model
*>
fn void unload_model(assets::Registry* registry, assets::Model* model)
{
    free_meshes(registry.allocator, model.meshes);
    foreach (level : model.levels) free_meshes(registry.allocator, level.meshes);
    alloc::free(registry.allocator, model.levels);
    *model = {};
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
import magic;

// --- Types ---

struct ModelWriter
{
    char[] data; // Empty to count only. Not owned.
    sz size; // What is written.
}

struct ModelReader
{
    char[] data; // What is not read. Not owned.
}

<*
 @param [&inout] self
 @param [&in] model
*>
fn void ModelWriter.write(&self, assets::Model* model)
{
    self.write_meshes(model.meshes);
    self.write_count(model.levels.len);
    foreach (&level : model.levels)
    {
        self.add(&level.size, float::size);
        self.write_meshes(level.meshes);
    }
}

<*
 @param [&inout] self
 @param [in] meshes
*>
fn void ModelWriter.write_meshes(&self, assets::Mesh[] meshes)
{
    self.write_count(meshes.len);
    foreach (mesh : meshes)
    {
        self.write_count(mesh.material_slot);
        self.write_count(mesh.vertices.len);
        self.write_count(mesh.indices.len);
        self.add(mesh.vertices.ptr, mesh.vertices.len * assets::Vertex::size);
        self.add(mesh.indices.ptr, mesh.indices.len * uint::size);
    }
}

<* @param [&inout] self *>
fn void ModelWriter.write_count(&self, ulong count)
{
    uint written = (uint)count;
    self.add(&written, uint::size);
}

<*
 @param [&inout] self
 @param [in] from
*>
fn void ModelWriter.add(&self, void* from, sz size)
{
    if (self.data.len) mem::copy(self.data.ptr + self.size, from, size);
    self.size += size;
}

<*
 @param [&inout] self
 @return? BAD_MESH
*>
fn assets::Mesh[]? ModelReader.try_read_meshes(&self, Allocator allocator)
{
    assets::Mesh[] meshes = alloc::new_array(allocator, assets::Mesh, self.try_read_count(3 * uint::size)!);
    defer catch free_meshes(allocator, meshes);
    foreach (&mesh : meshes)
    {
        mesh.material_slot = (uint)self.try_read_count(0)!;
        sz vertices = self.try_read_count(assets::Vertex::size)!;
        sz indices = self.try_read_count(uint::size)!;
        mesh.vertices = alloc::new_array(allocator, assets::Vertex, vertices);
        self.try_read(mesh.vertices.ptr, vertices * assets::Vertex::size)!;
        mesh.indices = alloc::new_array(allocator, uint, indices);
        self.try_read(mesh.indices.ptr, indices * uint::size)!;
    }
    return meshes;
}

<*
 @param [&inout] self
 @param item_size : "the least that one of the counted things takes, so that a bad count allocates nothing"
 @return? BAD_MESH
*>
fn sz? ModelReader.try_read_count(&self, sz item_size)
{
    uint count;
    self.try_read(&count, uint::size)!;
    if (count * item_size > self.data.len) return BAD_MESH~;
    return count;
}

<*
 @param [&inout] self
 @param [out] to
 @return? BAD_MESH : "the data stops before"
*>
fn void? ModelReader.try_read(&self, void* to, sz size)
{
    if (size > self.data.len) return BAD_MESH~;
    if (!size) return;
    mem::copy(to, self.data.ptr, size);
    self.data = self.data[size..];
}
