<* A gem that streams the world: it loads the domains near the camera, and unloads the ones that are far from it. *>
module world_streaming;
import std::collections::list, magic, magic::ecs::components;

// --- Constants and faults ---

<*
 A chunk unloads at this many times its distance. A camera that goes to and fro at the distance thus does not load the
 chunk again and again.
*>
const float UNLOAD_FACTOR = 1.25;

const Chunk DEFAULT_CHUNK @private = { .distance = 100 };

// --- Types ---

<*
 A place where a domain loads when the camera comes near, on an entity that also has a `Transform`. The place is a cube.
 The `Transform` has its corner with the lowest numbers, which is also where the positions of the domain start.

     { "Transform": { "position": [50, 0, 0] }, "Chunk": { "domain": 102, "size": 50, "distance": 20 } }

 Put the chunks in a domain that the game loads. When it unloads, the domains of its chunks unload too. A change of the
 entities of a chunk is lost when the chunk unloads.
*>
struct Chunk
{
    assets::Handle{assets::Domain} domain @Lazy;
    float size; // The length of each side of the cube, in metres.
    float distance; // How near the camera comes to the cube before the domain loads, in metres.
}

struct PlacedChunk @private
{
    components::Transform* transform; // Not owned.
    Chunk* chunk; // Not owned.
}

struct Eye @private
{
    components::Transform* transform; // Not owned.
    components::Camera* camera; // Not owned.
}

<* A chunk whose domain the gem loaded, or tried to load. *>
struct LoadedChunk @private
{
    ecs::Entity entity;
    ecs::LoadedDomain domain; // 0 if it did not load. The gem tries again after the camera was far from the chunk.
    bool is_near; // In this frame.
}

<* The state of the gem. *>
struct Streaming @private
{
    ecs::World* world; // Not owned.
    List{LoadedChunk} chunks;
}

// --- Public API ---

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "world_streaming",
        "1.0",
        "Loads the domains near the camera",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_update = &on_update },
        state: gems::@state(Streaming)
    );
}

// --- Private API ---

module world_streaming @private;
import std::collections::list, std::math, magic, magic::ecs::components;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    Streaming* self = gem.state;
    // A hot reload keeps the state, and with it the chunks that are there.
    if (!self.world)
    {
        self.world = &gem.owner.world;
        self.chunks.init(gem.memory.allocator(ENTITY), 0);
    }
    gem.register_component(ecs::component_type{Chunk}(&DEFAULT_CHUNK));
}

<* @param [&inout] self *>
fn void Streaming.free(&self)
{
    foreach (loaded : self.chunks) self.world.unload(loaded.domain);
    self.chunks.free();
}

<*
 Unloads the chunks that are far from the camera, and loads the nearest one that is missing. It is only one in each
 frame, because a load takes time.

 @param [&inout] gem
*>
fn void on_update(gems::Gem* gem)
{
    Streaming* self = gem.state;
    maths::Vector3? eye = self.try_find_eye();
    if (catch eye) return; // The world stays as it is until there is a camera.

    foreach (&loaded : self.chunks) loaded.is_near = false;
    ecs::Entity nearest;
    Chunk next;
    maths::Vector3 corner;
    float least = float::inf;
    self.world.@each(PlacedChunk; ecs::Entity entity, PlacedChunk it)
    {
        float distance = distance_to(it.transform.position, it.chunk.size, eye);
        LoadedChunk* loaded = self.find(entity);
        if (loaded)
        {
            loaded.is_near = distance <= it.chunk.distance * UNLOAD_FACTOR;
        }
        else if (distance <= it.chunk.distance && distance < least)
        {
            least = distance;
            nearest = entity;
            next = *it.chunk;
            corner = it.transform.position;
        }
    };

    // Also a chunk whose entity is gone.
    foreach_r (i, loaded : self.chunks)
    {
        if (loaded.is_near) continue;
        self.world.unload(loaded.domain);
        self.chunks.remove_at(i);
    }
    if (nearest) self.load(nearest, next.domain, corner);
}

<* @param [&inout] self *>
fn void Streaming.load(
    &self,
    ecs::Entity entity,
    assets::Handle{assets::Domain} domain,
    maths::Vector3 corner)
{
    if (!domain.id) self.world.log.error("The chunk at %s names no domain.", corner);
    // The log of the assets says why a domain does not load.
    self.chunks.push({ .entity = entity, .domain = self.world.try_load(domain, corner) ?? 0 });
}

<*
 Gives the chunk of `entity`, or null if its domain must load.

 @param [&inout] self
*>
fn LoadedChunk* Streaming.find(&self, ecs::Entity entity)
{
    foreach (i, &loaded : self.chunks)
    {
        if (loaded.entity != entity) continue;
        if (!loaded.domain || self.world.is_loaded(loaded.domain)) return loaded;
        // The world unloaded it, such as for a new gem of the entities. The entity can then be a different one.
        self.chunks.remove_at(i);
        return null;
    }
    return null;
}

<*
 Gives the place of the first camera.

 @param [&inout] self
 @return? NOT_FOUND : "there is no camera, or its place is not a number"
*>
fn maths::Vector3? Streaming.try_find_eye(&self)
{
    self.world.@each(Eye; ecs::Entity entity, Eye it)
    {
        maths::Vector3 place = it.transform.position;
        return math::is_finite(place.x + place.y + place.z) ? place : NOT_FOUND~;
    };
    return NOT_FOUND~;
}

<* Gives the distance from `point` to the nearest place of the cube at `corner`, or 0 for a point in the cube. *>
fn float distance_to(maths::Vector3 corner, float size, maths::Vector3 point)
{
    maths::Vector3 gap;
    foreach (i, side : corner)
    {
        gap[i] = math::max(side - point[i], point[i] - side - size, 0.0f);
    }
    return gap.length();
}
