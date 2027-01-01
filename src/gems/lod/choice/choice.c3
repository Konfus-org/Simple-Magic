<* The choice of a level: how much detail an entity needs for the place that it takes in the picture. *>
module lod::choice;
import std::collections::list, std::collections::map, magic, magic::ecs::components;

// --- Constants and faults ---

<* How much an entity must grow past the size of its level to get more detail, so that it does not go to and fro. *>
const float MARGIN = 1.1;

// --- Types ---

<* What chooses the level of each entity of a world. *>
struct Chooser
{
    HashMap{ulong, Ball} balls; // Of each model with levels that an entity had, by the id of the model.
    List{ecs::Eye} eyes; // The cameras of the last update.
}

// --- Public API ---

<* @param [&inout] self *>
fn void Chooser.init(&self, Allocator allocator)
{
    self.balls.init(allocator);
    self.eyes.init(allocator, 0);
}

<* @param [&inout] self *>
fn void Chooser.free(&self)
{
    self.balls.free();
    self.eyes.free();
}

<*
 Gives each entity the level for the camera in which it is largest. An entity that no camera can see gets the simplest
 one.

 @param [&inout] self
 @param [&inout] world
*>
fn void Chooser.update(&self, ecs::World* world)
{
    world.find_eyes(&self.eyes);
    ulong last_id;
    assets::ModelLevel[] levels;
    Ball ball;
    world.@each(ModelRow; ecs::Entity entity, ModelRow it)
    {
        assets::Handle{assets::Model} handle = it.renderer.model;
        // The entities with one model are most often one after the other.
        if (handle.id != last_id)
        {
            last_id = handle.id;
            assets::Model*? model = assets::try_get(world.assets, handle);
            levels = {};
            if (try model) levels = model.levels;
            if (levels.len) ball = self.ball_of(world.assets, handle, model) ?? {};
        }
        components::Renderer* renderer = it.renderer;
        float size = levels.len ? ball.size_for(self.eyes.array_view(), it.transform, renderer.layer) : 0;
        renderer.level = level_for(levels, size, renderer.level);
    };
}

<*
 Gives each entity its full model.

 @param [&inout] world
*>
fn void clear(ecs::World* world)
{
    world.@each(ModelRow; ecs::Entity entity, ModelRow it) { it.renderer.level = 0; };
}

// --- Private API ---

module lod::choice @private;
import std::math, magic, magic::ecs::components;

// --- Types ---

<* The sphere around the box of a model, in the space of the model. *>
struct Ball
{
    maths::Vector3 middle;
    float radius; // In metres.
    ulong version; // Of the asset.
}

struct ModelRow
{
    components::Transform* transform; // Not owned.
    components::Renderer* renderer; // Not owned.
}

<*
 @param [&inout] self
 @param [&inout] registry
 @param [&in] model : "the asset of `handle`"
 @return? assets::NOT_LOADED
*>
fn Ball? Chooser.ball_of(&self, assets::Registry* registry, assets::Handle{assets::Model} handle, assets::Model* model)
{
    ulong version = assets::try_version(registry, handle)!;
    if (try known = self.balls.get(handle.id) && known.version == version) return known;
    Ball ball = ball_around(model);
    ball.version = version;
    self.balls.set(handle.id, ball);
    return ball;
}

<* @param [&in] model *>
fn Ball ball_around(assets::Model* model)
{
    maths::Vector3 low = float::inf;
    maths::Vector3 high = -float::inf;
    foreach (&mesh : model.meshes)
    {
        foreach (&vertex : mesh.vertices)
        {
            low = math::min(low, vertex.position);
            high = math::max(high, vertex.position);
        }
    }
    if (low.x > high.x) return {}; // It has no vertex.
    return { .middle = (low + high) * 0.5f, .radius = (high - low).length() * 0.5f };
}

<*
 Gives the largest size that a camera sees of a model, as a part of the height of the window. The direction of the
 camera does not count: what is behind it can have a shadow in front, and a turn must not change the detail.

 @param [&in] self
 @param [in] eyes
 @param [&in] place
 @param layer : "of the entity"
*>
fn float Ball.size_for(&self, ecs::Eye[] eyes, components::Transform* place, uint layer)
{
    maths::Vector3 scale = place.scale;
    float radius = self.radius * max(math::abs(scale.x), math::abs(scale.y), math::abs(scale.z));
    maths::Vector3 middle = place.position + place.rotation * (self.middle * scale);
    float size;
    foreach (&eye : eyes)
    {
        if (!(eye.camera.layers >> layer & 1)) continue;
        float distance = (middle - eye.transform.position).length();
        float angle = eye.camera.field_of_view * (float)math::PI / 360;
        size = max(size, radius * eye.camera.area.height / (distance * math::tan(angle)));
    }
    return size;
}

<*
 Gives the level for a size. 0 is the full model.

 @param [in] levels
 @param last : "the level that the entity has now"
*>
fn char level_for(assets::ModelLevel[] levels, float size, char last)
{
    foreach (i, level : levels)
    {
        float limit = i < last ? level.size * MARGIN : level.size;
        if (size >= limit) return (char)i;
    }
    return (char)levels.len;
}
