<* The choice of a level: how much detail an entity needs for the place that it takes in the picture. *>
module lod::choice;
import std::collections::list, std::collections::map, std::math, lod, magic, magic::ecs::components;

// --- Constants and faults ---

<* How much nearer than the start of its level an entity must be for more detail, so that it does not go to and fro. *>
const float MARGIN = 1.1;

<* The tangent of half the angle for which a level has its distance. *>
const float TANGENT = 0.57735027;

<* The levels of a model that leaves them to the gem. The sizes are parts of the height of the window. *>
const DefaultLevel[*] DEFAULTS = { { 0.4, 0.25 }, { 0.2, 0.06 }, { 0.1, 0.015 } };

// --- Types ---

struct DefaultLevel
{
    float size; // The level starts when the model is smaller than this in the picture.
    float triangles; // As in `lod::Level`.
}

<* The sphere around the box of a model, in the space of the model. *>
struct Ball
{
    maths::Vector3 middle;
    float radius; // In metres.
}

<* What chooses the level of each entity of a world. It is a user of each level of the models that the world shows. *>
struct Chooser
{
    HashMap{ulong, KnownModel} models; // By the id of the full model.
    // The id of the full model of each level. It stays after the model is gone: an entity can still have a level.
    HashMap{ulong, ulong} full_ids;
    List{ecs::Eye} eyes; // The cameras of the last update.
}

// --- Public API ---

<* @param [&inout] self *>
fn void Chooser.init(&self, Allocator allocator)
{
    self.models.init(allocator);
    self.full_ids.init(allocator);
    self.eyes.init(allocator, 0);
}

<* @param [&inout] self : "after `clear`" *>
fn void Chooser.free(&self)
{
    self.models.free();
    self.full_ids.free();
    self.eyes.free();
}

<*
 Gives the `Renderer` of each entity the level for the camera in which it is largest. An entity that no camera can see
 gets the simplest one. If a game gives an entity a different model, that one counts from the next update.

 @param [&inout] self
 @param [&inout] world
*>
fn void Chooser.update(&self, ecs::World* world)
{
    self.forget_old(world.assets);
    world.find_eyes(&self.eyes);
    assets::Handle{assets::Model} last;
    assets::Handle{assets::Model} full;
    KnownModel* known;
    world.@each(ModelRow; ecs::Entity entity, ModelRow it)
    {
        assets::Handle{assets::Model}* shown = &it.renderer.model;
        // The entities with one model are most often one after the other.
        if (shown.id != last.id)
        {
            last = *shown;
            full = self.full_of(last);
            known = self.find(world.assets, full);
        }
        if (known && known.levels.len)
        {
            float distance = known.ball.distance_to(self.eyes.array_view(), it.transform, it.renderer.layer);
            *shown = known.choose(distance, last);
        }
        else if (shown.id != full.id)
        {
            *shown = full;
        }
    };
}

<*
 Gives each entity its full model, and unloads the levels.

 @param [&inout] self
 @param [&inout] world
*>
fn void Chooser.clear(&self, ecs::World* world)
{
    world.@each(ModelRow; ecs::Entity entity, ModelRow it)
    {
        it.renderer.model = self.full_of(it.renderer.model);
    };
    self.models.@each(; ulong id, KnownModel known) { known.free(world.assets, self.models.allocator); };
    self.models.clear();
    self.full_ids.clear();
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
 Gives the levels of a model: the ones of its trait, or the ones of the gem for its size.

 @param [&in] trait
 @param radius : "of the model"
 @return "from `allocator`, or the ones of the trait if that has some"
*>
fn lod::Level[] levels_for(Allocator allocator, lod::Lod* trait, float radius)
{
    if (trait.levels.len) return trait.levels;
    lod::Level[] levels = alloc::new_array(allocator, lod::Level, DEFAULTS.len);
    foreach (i, level : DEFAULTS) levels[i] = { distance_of(radius, level.size), level.triangles, {} };
    return levels;
}

<* Gives the distance from which a model has the size, as a part of the height of the window. It is its own inverse. *>
fn float distance_of(float radius, float size) => radius / (size * TANGENT);

// --- Private API ---

module lod::choice @private;
import std::collections::list, std::math, lod, magic, magic::ecs::components;

// --- Types ---

<* A model that the world shows, also one with no level, so that the gem reads its meta file one time. *>
struct KnownModel
{
    assets::Handle{assets::Model} full;
    Ball ball;
    ReadyLevel[] levels; // From near to far. Owned.
    ulong version; // Of the full model.
}

struct ReadyLevel
{
    assets::Handle{assets::Model} model;
    float distance; // As in `lod::Level`.
}

struct ModelRow
{
    components::Transform* transform; // Not owned.
    components::Renderer* renderer; // Not owned.
}

<*
 Forgets each model that the world no longer uses, or whose file changed.

 @param [&inout] self
 @param [&inout] registry
*>
fn void Chooser.forget_old(&self, assets::Registry* registry) => @pool()
{
    foreach (id : self.models.tkeys())
    {
        KnownModel known = self.models.get(id) ?? {};
        if ((assets::try_version(registry, (assets::Handle{assets::Model}){ id }) ?? 0) == known.version) continue;
        known.free(registry, self.models.allocator);
        self.models.remove(id);
    }
}

<*
 Gives the full model of a level, or `shown` if that is no level.

 @param [&in] self
*>
fn assets::Handle{assets::Model} Chooser.full_of(&self, assets::Handle{assets::Model} shown)
{
    return { self.full_ids.get(shown.id) ?? shown.id };
}

<*
 Gives what the gem knows of a model, and loads its levels at the first use.

 @param [&inout] self
 @param [&inout] registry
 @return "not owned, valid until the next `find`; null for a model that is not loaded"
*>
fn KnownModel* Chooser.find(&self, assets::Registry* registry, assets::Handle{assets::Model} full) => @pool()
{
    if (try known = self.models.get_ref(full.id)) return known;
    assets::Model*? model = assets::try_get(registry, full);
    if (catch model) return null;

    KnownModel made = { .full = full, .ball = ball_around(model), .version = assets::try_version(registry, full) ?? 0 };
    lod::Lod*? trait = registry.try_get_trait(full, lod::Lod);
    if (try trait)
    {
        List{ReadyLevel} ready;
        ready.tinit();
        foreach (level : trait.levels)
        {
            if (!level.model.id) continue; // Nothing baked it.
            if (catch assets::try_load(registry, level.model)) continue; // The log says why.
            ready.push({ level.model, level.distance });
        }
        made.levels = ready.to_array(self.models.allocator);
        foreach (level : made.levels) self.full_ids.set(level.model.id, full.id);
    }
    self.models.set(full.id, made);
    return self.models.get_ref(full.id) ?? null;
}

<*
 @param [&inout] self
 @param [&inout] registry
*>
fn void KnownModel.free(&self, assets::Registry* registry, Allocator allocator)
{
    foreach (level : self.levels) assets::unload(registry, level.model);
    alloc::free(allocator, self.levels);
}

<*
 Gives the distance of an entity from the nearest camera, as `lod::Level` has it. The direction of the camera does not
 count: what is behind it can have a shadow in front, and a turn must not change the detail.

 @param [&in] self
 @param [in] eyes
 @param [&in] place
 @param layer : "of the entity"
*>
fn float Ball.distance_to(&self, ecs::Eye[] eyes, components::Transform* place, uint layer)
{
    maths::Vector3 scale = place.scale;
    maths::Vector3 middle = place.position + place.rotation * (self.middle * scale);
    float nearest = float::inf;
    foreach (&eye : eyes)
    {
        if (!(eye.camera.layers >> layer & 1)) continue;
        float tangent = math::tan(eye.camera.field_of_view * (float)math::PI / 360);
        float distance = (middle - eye.transform.position).length() * tangent / eye.camera.area.height;
        nearest = min(nearest, distance);
    }
    return nearest / (TANGENT * max(math::abs(scale.x), math::abs(scale.y), math::abs(scale.z)));
}

<*
 @param [&in] self
 @param last : "what the entity shows now"
 @return "the level for the distance, or the full model"
*>
fn assets::Handle{assets::Model} KnownModel.choose(&self, float distance, assets::Handle{assets::Model} last)
{
    sz now; // The level that the entity has now. 0 is the full model.
    foreach (i, level : self.levels) if (level.model.id == last.id) now = i + 1;
    sz next;
    foreach (i, level : self.levels)
    {
        if (distance <= (i < now ? level.distance / MARGIN : level.distance)) break;
        next = i + 1;
    }
    return next ? self.levels[next - 1].model : self.full;
}
