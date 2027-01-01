<*
 A gem for the levels of detail of the models. It makes the levels with meshoptimizer when a model bakes, and it chooses
 the level of each entity while the app runs. Without it, each entity shows its full model.
*>
module lod;
import lod::choice, lod::pieces, meshopt_c, magic;

// --- Constants and faults ---

<* A model with fewer triangles has no levels. The GPU draws it as fast as a simpler one. *>
const sz MIN_TRIANGLES @private = 500;

<* A level must have less than this part of the triangles of the one before it, or it is not worth its memory. *>
const float MAX_PART @private = 0.75;

<* How far a surface can move in the picture, in pixels of a window that is `WINDOW_HEIGHT` high. *>
const float MAX_ERROR @private = 2;

const float WINDOW_HEIGHT @private = 1080;

<* How much a change of the normal and of the uv counts beside a move of the surface. *>
const float[5] WEIGHTS @private = { 0.5, 0.5, 0.5, 1, 1 };

const Target[*] TARGETS @private = { { 0.4, 0.25 }, { 0.2, 0.06 }, { 0.1, 0.015 } };

// --- Types ---

<* What a level must be. *>
struct Target @private
{
    float size; // As in `assets::ModelLevel`.
    float part; // Of the triangles of the model.
}

// --- Public API ---

<* @param [&out] out *>
fn uint describe(void* out, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        out,
        abi,
        "lod",
        "1.0",
        "Shows simpler versions of the models at a large distance",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload, .on_update = &on_update },
        state: gems::@state(State)
    );
}

// --- Private API ---

module lod @private;
import std::collections::list, std::hash::fnv64a, std::math, lod::choice, lod::pieces, meshopt_c, magic;

<* The state of the gem. *>
struct State
{
    bool is_ready; // Also after a hot reload, which keeps the state.
    choice::Chooser chooser;
}

<* @param [&inout] self *>
fn void State.free(&self) => self.chooser.free();

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    State* self = gem.state;
    if (!self.is_ready) self.chooser.init(gem.memory.allocator(ENTITY));
    self.is_ready = true;
    $if build::HOT_RELOAD: // A release bakes nothing.
        gem.register_bake_step(assets::bake_step{assets::Model}(&try_add_levels, version()));
    $endif
}

<* @param [&inout] gem *>
fn void on_update(gems::Gem* gem)
{
    State* self = gem.state;
    self.chooser.update(&gem.app.world);
}

<*
 Nothing changes a level after this, so no entity keeps a simple model.

 @param [&inout] gem
*>
fn void on_unload(gems::Gem* gem) => choice::clear(&gem.app.world);

<*
 Gives the hash of each file that a level depends on, so that nobody has to give the gem a new number. `deps.sh` has the
 version of meshoptimizer.
*>
fn ulong version()
{
    ulong version;
    $if build::HOT_RELOAD:
        version = version * 31 + fnv64a::hash($embed("lod.c3"));
        version = version * 31 + fnv64a::hash($embed("bindings.c3"));
        version = version * 31 + fnv64a::hash($embed("pieces/pieces.c3"));
        version = version * 31 + fnv64a::hash($embed("deps.sh"));
    $endif
    return version;
}

<*
 Gives the model its levels, if its file has none.

 @param [&in] source
 @param [&inout] model
*>
fn void? try_add_levels(assets::Source* source, Allocator allocator, assets::Model* model)
{
    if (!model.levels.len) model.levels = make_levels(allocator, model);
}

<*
 @param [&in] model
 @return "each slice is from `allocator`; empty for a model that is simple already"
*>
fn assets::ModelLevel[] make_levels(Allocator allocator, assets::Model* model) => @pool()
{
    sz last = count_triangles(model.meshes);
    if (last < MIN_TRIANGLES) return {};
    List{assets::ModelLevel} levels;
    levels.tinit();
    foreach (target : TARGETS)
    {
        assets::ModelLevel level = {
            .size = target.size, .meshes = alloc::new_array(allocator, assets::Mesh, model.meshes.len)
        };
        foreach (i, &mesh : model.meshes) level.meshes[i] = simplify(allocator, mesh, target);
        sz triangles = count_triangles(level.meshes);
        if (!triangles || triangles > (sz)((float)last * MAX_PART)) continue;
        last = triangles;
        levels.push(level);
    }
    return levels.to_array(allocator);
}

<*
 @param [&in] mesh
 @return "each slice is from `allocator`"
*>
fn assets::Mesh simplify(Allocator allocator, assets::Mesh* mesh, Target target) => @pool()
{
    pieces::Shape shape = pieces::find(mesh);
    float whole = (float)count_triangles({ *mesh });
    sz triangles = (sz)(whole * target.part);
    if (!shape.is_leaves(mesh))
    {
        float error = MAX_ERROR / (WINDOW_HEIGHT * target.size);
        char[] stays = shape.find_seams(mesh);
        return reduce(allocator, mesh, triangles, error, meshopt_c::PRUNE, stays.ptr);
    }
    // First a simpler form of each leaf, so that more of them can stay.
    sz simpler = max((sz)(whole * math::sqrt(target.part) / 2), (sz)pieces::MIN_KEPT * 2);
    assets::Mesh flat = reduce(tmem, mesh, simpler, 1, 0, null);
    shape = pieces::find(&flat);
    return shape.thin(allocator, &flat, triangles, pieces::area(mesh));
}

<*
 @param [&in] mesh
 @param triangles : "the result has more if `max_error` stops it first"
 @param max_error : "how far a surface can move, as a part of the size of the mesh"
 @param [in] stays : "1 for each vertex that must stay; null for none"
 @return "each slice is from `allocator`"
*>
fn assets::Mesh reduce(
    Allocator allocator,
    assets::Mesh* mesh,
    sz triangles,
    float max_error,
    uint options,
    char* stays
) => @pool()
{
    if (!mesh.indices.len) return { .material_slot = mesh.material_slot };
    uint[] indices = alloc::new_array(tmem, uint, mesh.indices.len);
    float[5] weights = WEIGHTS;
    usz count = meshopt_c::simplify(
        indices.ptr,
        mesh.indices.ptr,
        mesh.indices.len,
        (float*)&mesh.vertices[0].position,
        mesh.vertices.len,
        assets::Vertex::size,
        (float*)&mesh.vertices[0].normal, // The uv comes after it.
        assets::Vertex::size,
        &weights,
        weights.len,
        stays,
        (usz)triangles * 3,
        max_error,
        options | meshopt_c::PERMISSIVE,
        null
    );
    return pieces::compact(allocator, mesh, indices[:(sz)count]);
}

<* @param [in] meshes *>
fn sz count_triangles(assets::Mesh[] meshes)
{
    sz count;
    foreach (&mesh : meshes) count += mesh.indices.len / 3;
    return count;
}
