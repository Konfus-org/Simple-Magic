<*
 A gem that makes the levels of the models with meshoptimizer when they bake. A release has its models baked, so it does
 not have this gem.
*>
module meshopt;
import meshopt::pieces, meshopt_c, magic;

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
        "meshopt",
        "1.0",
        "Makes simpler versions of the models for a large distance",
        "Jeremy Hummel",
        implements: gems::@implements(
            (assets::SimplifierApi){ .make_levels = &make_levels, .version = &version }
        )
    );
}

// --- Private API ---

module meshopt @private;
import std::collections::list, std::hash::fnv64a, std::math, meshopt::pieces, meshopt_c, magic;

<*
 Gives the hash of each file that a level depends on, so that nobody has to give the gem a new number. `deps.sh` has the
 version of meshoptimizer.

 @param [&in] simplifier
*>
fn ulong version(assets::Simplifier* simplifier)
{
    ulong version;
    $if build::HOT_RELOAD:
        version = version * 31 + fnv64a::hash($embed("meshopt.c3"));
        version = version * 31 + fnv64a::hash($embed("pieces/pieces.c3"));
        version = version * 31 + fnv64a::hash($embed("deps.sh"));
    $endif
    return version;
}

<*
 @param [&inout] simplifier
 @param [&in] model
*>
fn assets::ModelLevel[] make_levels(
    assets::Simplifier* simplifier,
    Allocator allocator,
    assets::Model* model
) => @pool()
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
        if (!triangles || triangles > (sz)((float)last * MAX_PART))
        {
            assets::free_meshes(allocator, level.meshes);
            continue;
        }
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
