<* A gem that streams the world: it loads the domains near the players, and unloads the ones that are far from them. *>
module world_streaming;
import std::collections::list, magic, magic::ecs::components;

// --- Constants and faults ---

<*
 The tag of each camera that the gem follows. A world can have more than one, such as for a split screen, and a camera
 without the tag, such as one for a map, loads nothing.

     app.world.add_tag(camera, world_streaming::PLAYER);
*>
const String PLAYER = "player";

<*
 A chunk unloads at this many times its distance. A camera that goes to and fro at the distance thus does not load the
 chunk again and again.
*>
const float UNLOAD_FACTOR = 1.25;

const Chunk DEFAULT_CHUNK @private = { .distance = 100 };

// --- Types ---

<*
 A place where a domain loads when a camera with the tag `PLAYER` comes near, on an entity that also has a `Transform`.
 The place is a cube. The `Transform` has its corner with the lowest numbers, which is also where the positions of the
 domain start.

     { "Transform": { "position": [50, 0, 0] }, "Chunk": { "domain": 102, "size": 50, "distance": 20 } }

 Put the chunks in a domain that the game loads. When it unloads, the domains of its chunks unload too. A chunk that
 moves or gets a different domain loads again, so do not move one in each frame. A change of the entities of a chunk is
 lost when the chunk unloads.
*>
struct Chunk
{
    assets::Handle{assets::Domain} domain @Lazy;
    float size; // The length of each side of the cube, in metres.
    float distance; // How near a camera comes to the cube before the domain loads, in metres.
}

struct ChunkRow @private
{
    components::Transform* transform; // Not owned.
    Chunk* chunk; // Not owned.
}

<* A chunk whose domain the gem loaded, or tried to load. *>
struct LoadedChunk @private
{
    ecs::Entity entity;
    assets::Handle{assets::Domain} asset;
    maths::Vector3 corner;
    ecs::LoadedDomain domain; // 0 for an empty handle and for a double.
    bool is_double; // The domain was there at the same place. The gem tries again when that one is gone.
    bool stays; // Set again in each frame.
}

<* The state of the gem. *>
struct Streaming @private
{
    ecs::World* world; // Not owned.
    List{LoadedChunk} chunks;
    List{ecs::Eye} eyes; // The cameras of the players in this frame.
    bool has_no_player; // The log has the warning about it.
}

// --- Public API ---

<* @param [&out] out *>
fn uint describe(void* out, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        out,
        abi,
        "world_streaming",
        "1.0",
        "Loads the domains near the players",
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
        self.world = &gem.app.world;
        self.chunks.init(gem.memory.allocator(ENTITY), 0);
        self.eyes.init(gem.memory.allocator(ENTITY), 0);
    }
    gem.register_component(ecs::component_type{Chunk}(&DEFAULT_CHUNK));
}

<* @param [&inout] self *>
fn void Streaming.free(&self)
{
    foreach (loaded : self.chunks) self.world.unload(loaded.domain);
    self.chunks.free();
    self.eyes.free();
}

<*
 Unloads the chunks that are far from each player, and loads the one that is missing and nearest to a player. It is
 only one in each frame, because a load takes time. With no camera of a player, only the chunks that are gone or that
 changed unload.

 @param [&inout] gem
*>
fn void on_update(gems::Gem* gem)
{
    Streaming* self = gem.state;
    self.world.find_eyes(&self.eyes);
    foreach_r (i, eye : self.eyes) if (!self.world.has_tag(eye.entity, PLAYER)) self.eyes.remove_at(i);
    bool has_eye = self.eyes.len() > 0;

    foreach (&loaded : self.chunks) loaded.stays = false;
    LoadedChunk nearest;
    float least = float::inf;
    bool has_chunk;
    self.world.@each(ChunkRow; ecs::Entity entity, ChunkRow it)
    {
        has_chunk = true;
        maths::Vector3 corner = it.transform.position;
        float distance = float::inf; // To the nearest player.
        foreach (&eye : self.eyes)
        {
            distance = math::min(distance, distance_to(corner, it.chunk.size, eye.transform.position));
        }
        LoadedChunk* loaded = self.find(entity);
        if (loaded)
        {
            loaded.stays = loaded.asset.id == it.chunk.domain.id && loaded.corner == corner
                && (!has_eye || distance <= it.chunk.distance * UNLOAD_FACTOR)
                && (!loaded.is_double || self.world.is_loaded_at(loaded.asset, corner));
        }
        else if (has_eye && distance <= it.chunk.distance && distance < least)
        {
            least = distance;
            nearest = { .entity = entity, .asset = it.chunk.domain, .corner = corner };
        }
    };

    bool has_unloaded;
    foreach_r (i, loaded : self.chunks)
    {
        if (loaded.stays) continue;
        has_unloaded = true;
        self.world.unload(loaded.domain);
        self.chunks.remove_at(i);
    }
    // After an unload, `has_chunk` can be for a chunk that is gone now.
    if (!has_unloaded)
    {
        bool has_no_player = has_chunk && !has_eye;
        if (has_no_player && !self.has_no_player)
        {
            self.world.log.warn("No chunk loads, because no camera that can see has the tag '%s'.", PLAYER);
        }
        self.has_no_player = has_no_player;
    }

    // The nearest chunk can be in a domain that is gone now, or that goes in the next frame. Domains that name each
    // other would else load again and again.
    if (nearest.entity && !has_unloaded) self.load(nearest);
}

<*
 @param [&inout] self
 @param chunk : "with no `domain`"
*>
fn void Streaming.load(&self, LoadedChunk chunk)
{
    if (!chunk.asset.id)
    {
        self.world.log.error("The chunk at %s names no domain.", chunk.corner);
    }
    else if (self.world.is_loaded_at(chunk.asset, chunk.corner))
    {
        // A domain with a chunk of itself would load again and again.
        self.world.log.error("The domain %d is not loaded two times at %s.", chunk.asset.id, chunk.corner);
        chunk.is_double = true;
    }
    else
    {
        // A domain that does not load is a cube at its place, and the log of the assets says why.
        chunk.domain = self.world.try_load(chunk.asset, chunk.corner) ?? 0;
    }
    self.chunks.push(chunk);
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
 Gives the distance from `point` to the nearest place of the cube at `corner`, or 0 for a point in the cube. A cube
 whose corner is not a number is at no distance that is near.
*>
fn float distance_to(maths::Vector3 corner, float size, maths::Vector3 point)
{
    if (!math::is_finite(corner.x + corner.y + corner.z)) return float::inf;
    maths::Vector3 gap;
    foreach (i, side : corner)
    {
        gap[i] = math::max(side - point[i], point[i] - side - size, 0.0f);
    }
    return gap.length();
}
