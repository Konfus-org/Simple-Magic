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
    bool must_open; // The window had no area at the init, so the first frame with an area opens Filament.
}

<* An entity that the gem draws. *>
struct RendererRow @private
{
    components::Transform* transform; // Not owned.
    components::Renderer* renderer; // Not owned.
}

<* An entity that lights the others. *>
struct LightRow @private
{
    components::Transform* transform; // Not owned.
    components::Light* light; // Not owned.
}

// --- Public API ---

<* @param [&out] out *>
fn uint describe(void* out, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        out,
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
                .present = &present,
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
    self.app = gem.app;
    self.cache.init(gem.memory.allocator(RENDERING), &gem.app.assets);
    gem.register_asset_loader(assets::loader{assets::Shader}({ "glsl" }, &try_load_shader, &unload_shader));
    gem.app.renderer.backend = self;
}

<* @param [&inout] gem *>
fn void on_unload(gems::Gem* gem)
{
    Filament* self = gem.state;
    self.close();
    self.cache.free();
    // A gem that took over the renderer has its own data there.
    if (gem.app.renderer.backend == gem.state) gem.app.renderer.backend = null;
}

<*
 @param [&inout] renderer
 @param [&in] window
*>
fn bool init(graphics::Renderer* renderer, graphics::Backend backend, platform::Window* window)
{
    Filament* self = renderer.backend;
    debug::Log* log = &self.app.log;
    if (self.state || self.must_open)
    {
        log.warn("Filament was initialized twice; ignoring the second time.");
        return true;
    }
    if (catch try_backend(backend))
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

    self.backend = backend;
    // Filament stops the app if it cannot make a swap chain, and a window that starts minimized can have no area.
    self.must_open = !filament_c::has_area(window.native.handle);
    return self.must_open || self.open(window);
}

<*
 @param [&inout] self
 @param [&in] window
 @return "false if there is nothing to draw with"
*>
fn bool Filament.open(&self, platform::Window* window)
{
    debug::Log* log = &self.app.log;
    filament_c::Backend wanted = try_backend(self.backend) ?? DEFAULT; // The init refused the others.
    self.state = filament_c::open(window.native.handle, wanted, &write_to_magic_log, log);
    if (!self.state)
    {
        log.error("Filament did not start.");
        return false;
    }
    self.cache.state = self.state;
    log.info("Filament draws with %s.", filament_c::backend_name(self.state));
    return true;
}

<* @param [&in] window *>
fn bool has_area(platform::Window* window)
{
    return window.size.width && window.size.height && filament_c::has_area(window.native.handle);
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
    if (!has_area(window)) return false;
    if (self.must_open)
    {
        self.must_open = false;
        self.open(window);
    }
    if (!self.state) return false; // Filament did not start.
    if (filament_c::is_lost(self.state) && !self.start_again(window)) return false;
    return filament_c::begin_frame(self.state, window.size.width, window.size.height);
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
    return self.open(window);
}

<* @param [&inout] renderer *>
fn void draw_frame(graphics::Renderer* renderer, chrono::Millis dt)
{
    Filament* self = renderer.backend;
    self.cache.drop_old();

    self.light();
    filament_c::start_draws(self.state);
    self.app.world.@each(RendererRow; ecs::Entity entity, RendererRow it)
    {
        self.draw(it);
    };
    filament_c::end_draws(self.state);
}

<* @param [&inout] renderer *>
fn void present(graphics::Renderer* renderer)
{
    Filament* self = renderer.backend;
    ecs::Eye? eye = self.app.world.try_find_eye();
    if (catch eye)
    {
        filament_c::present(self.state, false);
        return;
    }
    filament_c::set_camera(
        self.state,
        (float*)&eye.transform.position,
        (float*)&eye.transform.rotation,
        eye.camera.field_of_view,
        eye.camera.near,
        eye.camera.far
    );
    filament_c::present(self.state, true);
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
    self.app.world.@each(LightRow; ecs::Entity entity, LightRow it)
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
fn void Filament.draw(&self, RendererRow it)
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
    self.must_open = false;
    if (!self.state) return;
    self.cache.clear();
    filament_c::close(self.state);
    self.state = {};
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
