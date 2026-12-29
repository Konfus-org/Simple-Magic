<* A gem that implements the renderer with Filament: it draws the entities of the world from the camera. *>
module filament;
import filament_c, magic;

// --- Types ---

<* The data of this gem, which `gem.state` and `renderer.backend` point at. *>
struct Filament @private
{
    app::Application* app; // Not owned.
    filament_c::State state; // Null while no window is open. Owned.
    filament::Cache cache; // What the GPU has of the assets.
    graphics::Backend backend; // The one that the app asked for.
    uint losses; // How many times the GPU was gone, each less than `LOSS_PERIOD` after the one before.
    chrono::Millis last_loss;
}

<* An entity that the gem draws. *>
struct Drawn @private
{
    components::Transform* transform; // Not owned.
    components::Renderer* renderer; // Not owned.
}

<* An entity that lights the others. *>
struct Shining @private
{
    components::Transform* transform; // Not owned.
    components::Light* light; // Not owned.
}

<* An entity that the gem can look from. *>
struct Eye @private
{
    components::Transform* transform; // Not owned.
    components::Camera* camera; // Not owned.
}

// --- Public API ---

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "filament",
        "1.0",
        "The renderer in Filament",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        implements: gems::@implements(
            (graphics::Api){
                .init = &init,
                .shutdown = &shutdown,
                .begin_frame = &begin_frame,
                .draw_frame = &draw_frame,
                .end_frame = &end_frame,
            }
        ),
        state: gems::@state(Filament),
        // Filament has threads that run its library.
        reload: WARM
    );
}

// --- Private API ---

module filament @private;
import filament_c, magic;

// --- Constants and faults ---

<* With this many losses of the GPU one after the other, a new start does not help. *>
const uint MAX_LOSSES = 3;

const chrono::Millis LOSS_PERIOD = 60_000;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    Filament* self = gem.state;
    self.app = gem.owner;
    self.cache.init(gem.memory.allocator(RENDERING), &gem.owner.assets);
    gem.owner.renderer.backend = self;
}

<* @param [&inout] gem *>
fn void on_unload(gems::Gem* gem)
{
    Filament* self = gem.state;
    self.close();
    self.cache.free();
    // A gem that took over the renderer has its own data there.
    if (gem.owner.renderer.backend == gem.state) gem.owner.renderer.backend = null;
}

<*
 @param [&inout] renderer
 @param [&in] window
*>
fn bool init(graphics::Renderer* renderer, graphics::Backend backend, platform::Window* window)
{
    Filament* self = renderer.backend;
    debug::Log* log = &self.app.log;
    if (self.state)
    {
        log.warn("Filament was initialized twice; ignoring the second time.");
        return true;
    }
    filament_c::Backend? wanted = try_backend(backend);
    if (catch wanted)
    {
        log.error("Filament cannot draw with %s. It can draw with OPENGL, VULKAN and METAL.", backend);
        return false;
    }
    if (window.native.system == WAYLAND)
    {
        log.error("Filament cannot draw on Wayland. To use X11, set SDL_VIDEO_DRIVER=x11.");
        return false;
    }
    if (!window.native.handle)
    {
        log.error("Filament has no window to draw to: the window has no handle.");
        return false;
    }

    self.state = filament_c::open(window.native.handle, wanted, &write_to_magic_log, log);
    if (!self.state)
    {
        log.error("Filament did not start.");
        return false;
    }
    self.cache.state = self.state;
    self.backend = backend;
    log.info("Filament draws with %s.", filament_c::backend_name(self.state));
    return true;
}

<* @param [&inout] renderer *>
fn void shutdown(graphics::Renderer* renderer) => ((Filament*)renderer.backend).close();

<*
 @param [&inout] renderer
 @param [&in] window
*>
fn bool begin_frame(graphics::Renderer* renderer, platform::Window* window)
{
    Filament* self = renderer.backend;
    if (!self.state) return false; // The init failed.
    // Before the restart, because Filament stops the app if it opens on a window with no area.
    if (!filament_c::begin_frame(self.state, window.size.width, window.size.height)) return false;
    if (!filament_c::is_lost(self.state)) return true;
    return self.start_again(window)
        && filament_c::begin_frame(self.state, window.size.width, window.size.height);
}

<*
 Opens Filament again after the GPU is gone, such as after a reset of its driver. The cache then fills itself again
 from the assets, which are in memory.

 @param [&inout] self
 @param [&in] window
 @return "false if there is nothing to draw with"
*>
fn bool Filament.start_again(&self, platform::Window* window)
{
    debug::Log* log = &self.app.log;
    chrono::Millis now = self.app.clock.timestamp();
    self.losses = now - self.last_loss < LOSS_PERIOD ? self.losses + 1 : 1;
    self.last_loss = now;
    self.close();
    if (self.losses >= MAX_LOSSES)
    {
        log.error("The GPU stopped %d times in a short time, so the app draws no more.", self.losses);
        return false;
    }
    log.error("The GPU stopped. The renderer starts again.");
    return init(&self.app.renderer, self.backend, window);
}

<* @param [&inout] renderer *>
fn void draw_frame(graphics::Renderer* renderer, chrono::Millis dt)
{
    Filament* self = renderer.backend;
    self.cache.drop_old();

    self.light();
    filament_c::start_draws(self.state);
    self.app.world.@each(Drawn; ecs::Entity entity, Drawn it)
    {
        self.draw(it);
    };
    filament_c::end_draws(self.state);
}

<* @param [&inout] renderer *>
fn void end_frame(graphics::Renderer* renderer)
{
    Filament* self = renderer.backend;
    bool has_camera;
    self.app.world.@each(Eye; ecs::Entity entity, Eye it)
    {
        // Only one entity can be the eye of the player, so the first one wins.
        if (!has_camera && can_see(it.camera))
        {
            has_camera = true;
            filament_c::set_camera(
                self.state,
                (float*)&it.transform.position,
                (float*)&it.transform.rotation,
                it.camera.field_of_view,
                it.camera.near,
                it.camera.far
            );
        }
    };
    filament_c::end_frame(self.state, has_camera);
}

<*
 Gives Filament the lights of the world.

 @param [&inout] self
*>
fn void Filament.light(&self)
{
    components::Light sun = { .kind = SUN };
    maths::Quaternion sun_rotation = maths::NO_ROTATION;
    bool has_light;
    filament_c::start_lamps(self.state);
    self.app.world.@each(Shining; ecs::Entity entity, Shining it)
    {
        has_light = true;
        if (it.light.kind != SUN)
        {
            filament_c::add_lamp(
                self.state,
                it.light.kind == SPOT,
                (float*)&it.transform.position,
                (float*)&it.transform.rotation,
                (float*)&it.light.color,
                it.light.intensity,
                it.light.range,
                it.light.angle
            );
        }
        else if (!sun.intensity)
        {
            sun = *it.light; // Filament has one sun, so the first one wins.
            sun_rotation = it.transform.rotation;
        }
    };
    filament_c::end_lamps(self.state);
    if (!has_light)
    {
        // So that the first model of a new game is not black.
        sun = components::DEFAULT_LIGHT;
        sun_rotation = maths::rotation(50, 40);
    }
    filament_c::set_sun(self.state, (float*)&sun_rotation, (float*)&sun.color, sun.intensity);
}

<*
 Draws each mesh of the model of an entity.

 @param [&inout] self
*>
fn void Filament.draw(&self, Drawn it)
{
    filament::GpuModel*? model = self.cache.try_model(it.renderer.model);
    if (catch model) return; // The log of the assets says why.
    foreach (mesh : model.meshes)
    {
        if (!mesh.buffers) continue;
        filament_c::Material material = self.cache.plain();
        if (mesh.material_slot < components::MAX_MATERIALS)
        {
            material = self.cache.material(it.renderer.materials[mesh.material_slot]);
        }
        filament_c::draw(
            self.state,
            mesh.buffers,
            material,
            (float*)&it.transform.position,
            (float*)&it.transform.rotation,
            (float*)&it.transform.scale
        );
    }
}

<*
 Closes Filament, if it is open.

 @param [&inout] self
*>
fn void Filament.close(&self)
{
    if (!self.state) return;
    self.cache.clear();
    filament_c::close(self.state);
    self.state = {};
}

<*
 Says if the numbers of the camera make a picture. Filament stops the app if they do not.

 @param [&in] camera
*>
fn bool can_see(components::Camera* camera)
{
    return camera.field_of_view > 0 && camera.field_of_view < 180 && camera.near > 0 && camera.far > camera.near;
}

<* @return? NOT_FOUND *>
fn filament_c::Backend? try_backend(graphics::Backend backend)
{
    switch (backend)
    {
        case NONE:   return DEFAULT;
        case OPENGL: return OPENGL;
        case VULKAN: return VULKAN;
        case METAL:  return METAL;
        default:     return NOT_FOUND~;
    }
}

<* @param [&in] context : "the log of the app" *>
fn void write_to_magic_log(void* context, CInt is_error, ZString message)
{
    // A line from Filament has no file and line of the engine, so the line gets the ones of this function.
    ((debug::Log*)context).at(is_error ? WARN : VERBOSE, $$FILE, $$LINE, "[Filament] %s", message);
}
