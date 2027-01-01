<* The renderer of the app: it reads the world and says to the `Api` what to draw. *>
module magic::graphics;
import std::collections::list, std::collections::map, std::sort, magic, magic::ecs::components;

// --- Types ---

<* The `Api` of a renderer, the data of its implementation, and what the core keeps between two frames. *>
struct Renderer
{
    graphics::Api api;
    void* backend; // The data of the backend, such as the device of a graphics gem.
    graphics::Resources resources;
    debug::Log* log; // Not owned.
    HashMap{graphics::Look, graphics::Group} groups; // What the last scene drew, which keeps its memory for the next.
    List{graphics::Group*} order; // The groups in the order of their draws. Not owned.
    HashMap{ulong, graphics::LastLevel} last_levels; // Of each entity whose model has more than one level.
    ulong frame; // The number of the scenes.
    ulong last_group; // The number of the last new group.
    List{ecs::Eye} eyes; // The cameras of the last frame.
    List{ecs::MissingDomain} missing_domains; // Of the last frame.
    bool has_extra_suns; // The log has the warning about them.
}

<* What makes two entities look the same. *>
struct Look @private
{
    ulong model;
    ulong[components::MAX_MATERIALS] materials;
    ulong layer; // As large as the others, because `hash` reads each byte.
    ulong level; // Of the model. 0 is the full model.
}

<* The entities with one look, which one call draws. *>
struct Group @private
{
    graphics::Look look;
    ulong number; // Keeps the order of two groups the same in each frame.
    // Both are only for the scene that the renderer draws now.
    graphics::Mesh mesh;
    graphics::Shader shader; // Of its first material.
    bool is_missing; // `mesh` is the cube in place of its model.
    List{components::Transform} transforms; // Empty between two frames.
}

struct ModelRow @private
{
    components::Transform* transform; // Not owned.
    components::Renderer* renderer; // Not owned.
}

struct LightRow @private
{
    components::Transform* transform; // Not owned.
    components::Light* light; // Not owned.
}

// --- Public API ---

<*
 Gets the renderer ready for its `Api`, which must be set.

 @param [&inout] self
 @param [&inout] assets : "must stay in memory until `free`"
 @param [&inout] log : "must stay in memory until `free`"
*>
fn void Renderer.init(&self, Allocator allocator, assets::Registry* assets, debug::Log* log)
{
    self.log = log;
    self.resources.init(allocator, self, assets);
    self.groups.init(allocator);
    self.last_levels.init(allocator);
    self.order.init(allocator, 0);
    self.eyes.init(allocator, 0);
    self.missing_domains.init(allocator, 0);
}

<*
 Closes the device of the renderer, after each thing that the GPU has. It can be closed already.

 @param [&inout] self
*>
fn void Renderer.close(&self)
{
    self.resources.clear();
    self.api.shutdown(self);
}

<*
 Frees what the core keeps. Call `close` first.

 @param [&inout] self
*>
fn void Renderer.free(&self)
{
    self.resources.free();
    self.groups.@each_entry(; entry) { entry.value.transforms.free(); };
    self.groups.free();
    self.last_levels.free();
    self.order.free();
    self.eyes.free();
    self.missing_domains.free();
}

<*
 Draws the world as each of its cameras sees it, and shows the frame.

 @param [&inout] self
 @param [&in] window
 @param [&inout] world
 @return "false if the renderer skipped the frame, such as when the window is minimized"
*>
fn bool Renderer.draw(&self, platform::Window* window, ecs::World* world)
{
    if (!self.api.begin_frame(self, window)) return false;

    self.resources.refresh();
    world.find_eyes(&self.eyes); // Before the models, whose detail is for the cameras.
    self.api.begin_scene(self);
    self.add_lights(world);
    self.draw_models(world);
    self.draw_missing_domains(world);
    self.api.end_scene(self);
    self.resources.drop_old();

    foreach (&eye : self.eyes)
    {
        graphics::Texture target;
        if (eye.camera.target.id)
        {
            target = self.resources.target(eye.camera.target);
            if (!target) continue; // The log says why.
        }
        graphics::View view = {
            .position = eye.transform.position,
            .rotation = eye.transform.rotation,
            .field_of_view = eye.camera.field_of_view,
            .near = eye.camera.near,
            .far = eye.camera.far,
            .area = eye.camera.area,
            .layers = eye.camera.layers,
        };
        self.api.begin_view(self, &view, target);
        self.api.end_view(self);
    }
    self.api.present(self);
    return true;
}

<* @param [&in] self *>
fn uint Look.hash(&self) => ((char*)self)[:Look::size].hash();

<* @param [&in] self *>
fn bool Look.equals(&self, graphics::Look other)
{
    return self.model == other.model && self.layer == other.layer && self.level == other.level
        && self.materials == other.materials;
}

// --- Private API ---

module magic::graphics @private;
import std::collections::list, std::collections::map, std::sort, magic, magic::ecs::components;

<*
 Gives the scene the lights of the world. A world with no light gets a bright day, so that the first model of a new game
 is not black.

 @param [&inout] self
 @param [&inout] world
*>
fn void Renderer.add_lights(&self, ecs::World* world)
{
    bool has_light;
    uint suns;
    world.@each(LightRow; ecs::Entity entity, LightRow it)
    {
        has_light = true;
        components::Light* light = it.light;
        maths::Vector3 position = it.transform.position;
        maths::Quaternion rotation = it.transform.rotation;
        switch (light.kind)
        {
            case SUN:
                if (!light.intensity) break; // It is off, such as at night.
                if (!suns++) self.api.add_sun(self, rotation, light.color, light.intensity);
            case POINT:
                self.api.add_point_light(self, position, light.color, light.intensity, light.range);
            case SPOT:
                self.api.add_spot_light(
                    self,
                    position,
                    rotation,
                    light.color,
                    light.intensity,
                    light.range,
                    light.angle
                );
        }
    };
    if (!has_light)
    {
        components::Light day = components::DEFAULT_LIGHT;
        self.api.add_sun(self, maths::rotation(50, 40), day.color, day.intensity);
    }
    if (suns > 1 && !self.has_extra_suns)
    {
        self.log.warn("The world has %d suns, and the renderer shows only the first one.", suns);
    }
    self.has_extra_suns = suns > 1;
}

<*
 Draws the entities that have a model. One call draws all that look the same, and those with one shader come one after
 the other, because a change of the shader is slow for the GPU.

 @param [&inout] self
 @param [&inout] world
*>
fn void Renderer.draw_models(&self, ecs::World* world)
{
    graphics::Group* group;
    ulong last_model;
    graphics::ModelCopy model;
    sz with_levels;
    self.frame++;
    world.@each(ModelRow; ecs::Entity entity, ModelRow it)
    {
        graphics::Look look = { .model = it.renderer.model.id, .layer = it.renderer.layer };
        if (look.model != last_model)
        {
            last_model = look.model;
            model = self.resources.model(it.renderer.model);
        }
        if (model.levels.len > 1)
        {
            with_levels++;
            look.level = self.level_of(entity, &model, &it);
        }
        foreach (i, handle : it.renderer.materials) look.materials[i] = handle.id;
        // The entities of one look are most often one after the other.
        if (!group || !group.look.equals(look)) group = self.group_of(look);
        group.transforms.push(*it.transform);
    };

    self.forget_levels(with_levels);
    self.remove_empty_groups();
    self.groups.@each_entry(; entry)
    {
        entry.value.mesh = self.resources.mesh({ entry.key.model }, (uint)entry.key.level);
        // An entity with no model is not a mistake.
        entry.value.is_missing = !entry.value.mesh && entry.key.model;
        if (entry.value.is_missing) entry.value.mesh = self.resources.missing_mesh();
        if (entry.value.mesh)
        {
            entry.value.shader = {};
            if (!entry.value.is_missing)
            {
                entry.value.shader = self.resources.material({ entry.key.materials[0] }).shader;
            }
            self.order.push(&entry.value);
        }
        else
        {
            entry.value.transforms.clear();
        }
    };
    sort::quicksort(self.order.array_view(), &compare_groups);

    foreach (Group* drawn : self.order)
    {
        // One more than an entity can have, for a slot of the model that is after them.
        graphics::Material[components::MAX_MATERIALS + 1] materials;
        if (drawn.is_missing)
        {
            graphics::Material cover = self.resources.missing_model({ drawn.look.model });
            foreach (&material : materials) *material = cover;
        }
        else
        {
            foreach (i, id : drawn.look.materials) materials[i] = self.resources.material({ id });
            materials[^1] = self.resources.material({});
        }
        self.api.draw(self, drawn.mesh, &materials, drawn.transforms.array_view(), (char)drawn.look.layer);
        drawn.transforms.clear();
    }
    self.order.clear();
}

<*
 Draws a cube at the place of each domain that did not load.

 @param [&inout] self
 @param [&inout] world
*>
fn void Renderer.draw_missing_domains(&self, ecs::World* world)
{
    world.find_missing_domains(&self.missing_domains);
    foreach (missing : self.missing_domains)
    {
        graphics::Mesh cube = self.resources.missing_mesh();
        if (!cube) return;
        graphics::Material[1] materials = { self.resources.missing_domain(missing.asset) };
        components::Transform[1] place = { components::DEFAULT_TRANSFORM };
        // It stands on the place, and is larger than the cube of a model.
        place[0].position = missing.position + (maths::Vector3){ 0, 1, 0 };
        place[0].scale = { 2, 2, 2 };
        self.api.draw(self, cube, &materials, &place, 0);
    }
}

<*
 @param [&inout] self
 @param [&in] model : "with more than one level"
 @param [&in] row
*>
fn uint Renderer.level_of(&self, ecs::Entity entity, graphics::ModelCopy* model, graphics::ModelRow* row)
{
    graphics::LastLevel* last = self.last_levels.get_or_create_ref((ulong)entity);
    float size = model.size_for(self.eyes.array_view(), row.transform, row.renderer.layer);
    *last = { model.level_for(size, last.level), self.frame };
    return last.level;
}

<*
 Forgets the level of each entity that this scene did not draw.

 @param [&inout] self
 @param drawn : "how many entities of this scene have a level"
*>
fn void Renderer.forget_levels(&self, sz drawn) => @pool()
{
    if (self.last_levels.len() == drawn) return;
    List{ulong} gone;
    gone.tinit();
    self.last_levels.@each(; ulong entity, graphics::LastLevel last)
    {
        if (last.frame != self.frame) gone.push(entity);
    };
    foreach (entity : gone) self.last_levels.remove(entity);
}

<*
 @param [&inout] self
 @return "not owned, valid until `remove_empty_groups`"
*>
fn graphics::Group* Renderer.group_of(&self, graphics::Look look)
{
    graphics::Group* group = self.groups.get_or_create_ref(look);
    if (!group.number) // It is new.
    {
        *group = { .look = look, .number = ++self.last_group };
        group.transforms.init(self.groups.allocator, 0);
    }
    return group;
}

<*
 Forgets each look that no entity has now.

 @param [&inout] self
*>
fn void Renderer.remove_empty_groups(&self) => @pool()
{
    List{graphics::Look} empty;
    empty.tinit();
    self.groups.@each_entry(; entry)
    {
        if (!entry.value.transforms.len()) empty.push(entry.key);
    };
    foreach (look : empty)
    {
        if (try group = self.groups.get_ref(look)) group.transforms.free();
        self.groups.remove(look);
    }
}

<*
 @param [&in] a
 @param [&in] b
*>
fn int compare_groups(graphics::Group* a, graphics::Group* b)
{
    if (a.shader != b.shader) return (uptr)a.shader < (uptr)b.shader ? -1 : 1;
    return a.number < b.number ? -1 : 1;
}
