<*
 A gem that loads models from the files of other programs with Assimp.

 A model has one mesh for each material that the file uses. The first of those materials is slot 0 of the entity that
 shows the model, and the others follow in the order of the file.
*>
module assimp;
import std::encoding::json, assimp_c, magic;

// --- Constants and faults ---

<* Assimp cannot read the file. The log says why. *>
excuse BAD_FILE @private;

// --- Types ---

<* What the meta file of a model can have. *>
struct Options @private
{
    float[3] origin; // The point of the file that becomes 0, 0, 0 of the model, in the space of the engine.
}

// --- Public API ---

<* @param [&out] out *>
fn uint describe(void* out, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        out,
        abi,
        "assimp",
        "1.0",
        "Loads models from .glb, .gltf, .fbx and .obj files",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load }
    );
}

// --- Private API ---

module assimp @private;
import std::collections::list, std::encoding::json, std::hash::fnv64a, assimp_c, magic;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    assets::Loader loader = assets::loader{assets::Model}(
        { "glb", "gltf", "fbx", "obj" },
        &assets::try_load_baked_model,
        &assets::unload_model,
        &try_bake_model
    );
    $if build::HOT_RELOAD:
        // The hash of what reads a model, so that nobody has to give the loader a new number.
        loader.bake_version = assets::baked_model_version() * 31 + fnv64a::hash($embed("assimp.c3"));
        loader.bake_version = loader.bake_version * 31 + fnv64a::hash($embed("wrapper.c"));
        loader.bake_version = loader.bake_version * 31 + fnv64a::hash($embed("deps.sh"));
    $endif
    gem.register_asset_loader(loader);
}

<* @param [&in] source *>
fn char[]? try_bake_model(assets::Source* source, Allocator allocator)
{
    assets::Model model;
    try_read_model(source, &model)!;
    defer assets::unload_model(source.registry, &model);
    return assets::bake_model(source, allocator, &model);
}

<*
 @param [&in] source
 @param [&inout] model
*>
fn void? try_read_model(assets::Source* source, assets::Model* model)
{
    @pool()
    {
        Options options = json::unmarshal(tmem, source.meta, Options)!;
        assimp_c::Reader reader = { .context = source, .open = &open_file, .close = &close_file };
        assimp_c::Scene scene = assimp_c::open_scene(source.path.zstr_tcopy(), reader);
        if (!scene)
        {
            source.registry.log.error("Assimp cannot read '%s': %s", source.path, assimp_c::error());
            return BAD_FILE~;
        }
        defer assimp_c::close_scene(scene);

        List{uint} used; // The materials that cover a triangle.
        used.tinit();
        for (uint material; material < assimp_c::count_materials(scene); material++)
        {
            usz vertices;
            usz indices;
            assimp_c::measure(scene, material, &vertices, &indices);
            if (vertices > uint::max || indices > uint::max) return BAD_FILE~;
            if (indices) used.push(material);
        }

        model.meshes = alloc::new_array(source.registry.allocator, assets::Mesh, used.len());
        defer catch assets::unload_model(source.registry, model);
        foreach (i, &mesh : model.meshes)
        {
            copy_mesh(source.registry.allocator, scene, used[i], mesh);
            mesh.material_slot = (uint)i;
            to_engine_space(mesh, options.origin);
            mesh.try_check()!;
        }
    };
}

<* @param [&out] mesh *>
fn void copy_mesh(Allocator allocator, assimp_c::Scene scene, uint material, assets::Mesh* mesh)
{
    usz vertices;
    usz indices;
    assimp_c::measure(scene, material, &vertices, &indices);
    *mesh = {
        .vertices = alloc::new_array(allocator, assets::Vertex, (sz)vertices),
        .indices = alloc::new_array(allocator, uint, (sz)indices),
    };
    assimp_c::copy(scene, material, (float*)mesh.vertices.ptr, mesh.indices.ptr);
}

<*
 Assimp has +X to the left and the front of a triangle counterclockwise. The engine has +X to the right and the front
 clockwise.

 @param [&inout] mesh
*>
fn void to_engine_space(assets::Mesh* mesh, float[3] origin)
{
    foreach (&vertex : mesh.vertices)
    {
        vertex.position[0] = -vertex.position[0];
        vertex.normal[0] = -vertex.normal[0];
        vertex.position -= (maths::Vector3)origin;
    }
    for (usz i; i < mesh.indices.len; i += 3)
    {
        @swap(mesh.indices[i + 1], mesh.indices[i + 2]);
    }
}

<*
 Assimp gets each file through the files of the app, so that a gem can supply them, and so that a change of a file that
 the model names, such as the `.bin` of a `.gltf`, bakes the model again.

 @param [&in] context : "the `assets::Source` of the model"
 @param [&out] size
*>
fn char* open_file(void* context, ZString path, usz* size)
{
    assets::Source* source = context;
    platform::FileSystem* files = source.registry.files;
    String? data = files.try_read_text(source.registry.allocator, path.str_view());
    if (catch data) return null;
    *size = data.len;
    return data.ptr;
}

<*
 @param [&in] context : "the `assets::Source` of the model"
 @param [&inout] data
*>
fn void close_file(void* context, char* data, usz size)
{
    assets::Source* source = context;
    alloc::free(source.registry.allocator, data);
}
