<* A gem that implements the renderer with Filament. *>
module filament;
import filament::shaders, filament_c, magic, magic::ecs::components;

// --- Types ---

<* The data of this gem, which `gem.state` and `renderer.backend` point at. *>
struct Filament @private
{
    app::Application* app; // Not owned.
    filament_c::State state; // Null while no window is open. Owned.
    filament::Materials materials; // What the scene draws with.
    graphics::Backend backend; // The one that the app asked for.
    uint losses; // How many times the GPU was gone, each less than `LOSS_PERIOD` after the one before.
    chrono::Millis last_loss;
    bool must_open; // The window had no area at the init, so the first frame with an area opens Filament.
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
                .upload_mesh = &upload_mesh,
                .drop_mesh = &drop_mesh,
                .upload_texture = &upload_texture,
                .make_texture = &make_texture,
                .drop_texture = &drop_texture,
                .upload_shader = &upload_shader,
                .drop_shader = &drop_shader,
                .begin_frame = &begin_frame,
                .begin_scene = &begin_scene,
                .add_sun = &add_sun,
                .add_point_light = &add_point_light,
                .add_spot_light = &add_spot_light,
                .draw = &draw,
                .end_scene = &end_scene,
                .begin_view = &begin_view,
                .end_view = fn(renderer) {}, // `present` draws the views.
                .present = &present,
            }
        ),
        state: gems::@state(Filament),
        // Filament has threads that run its library.
        reload: WARM,
        source_version: gems::@source_version(
            $embed("compiler.c3"),
            $embed("compiler.cpp"),
            $embed("deps.sh"),
            $embed("shaders/translator.c3"),
            $embed("shaders/tokens.c3"),
            $embed("shaders/messages.c3"),
            $embed("shaders/vertex.glsl"),
            $embed("shaders/fragment.glsl")
        )
    );
}

// --- Private API ---

module filament @private;
import filament_c, magic, magic::ecs::components;

// --- Constants and faults ---

<* With this many losses of the GPU one after the other, a new start does not help. *>
const uint MAX_LOSSES = 3;

const chrono::Millis LOSS_PERIOD = 60_000;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    Filament* self = gem.state;
    self.app = gem.app;
    self.materials.init(gem.memory.allocator(RENDERING), &gem.app.log);
    gem.app.renderer.backend = self;
    gem.register_baker(assets::baker{assets::Shader}(&try_compile_shader));
}

<* @param [&inout] gem *>
fn void on_unload(gems::Gem* gem)
{
    Filament* self = gem.state;
    // A gem that took over the renderer has its own data there.
    if (gem.app.renderer.backend == gem.state)
    {
        gem.app.renderer.close();
        gem.app.renderer.backend = null;
    }
    self.materials.free();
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
    self.materials.state = self.state;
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
 Opens Filament again after the GPU is gone, such as after a reset of its driver. The core then uploads what it draws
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
    self.app.renderer.resources.clear();
    self.close();
    if (self.losses >= MAX_LOSSES)
    {
        log.error("The GPU stopped %d times in a short time, so the app draws no more.", self.losses);
        return false;
    }
    log.error("The GPU stopped. The renderer starts again.");
    return self.open(window);
}

<*
 @param [&inout] renderer
 @param [&in] model
*>
fn graphics::Mesh upload_mesh(graphics::Renderer* renderer, assets::Model* model)
{
    Filament* self = renderer.backend;
    filament::Mesh* mesh = alloc::new(self.materials.allocator, filament::Mesh);
    mesh.parts = alloc::new_array(self.materials.allocator, filament::MeshPart, model.meshes.len);
    foreach (i, &part : model.meshes)
    {
        if (!part.indices.len) continue; // Filament refuses a mesh with no triangle.
        mesh.parts[i] = {
            .buffers = filament_c::create_mesh(
                self.state,
                part.vertices.ptr,
                (uint)part.vertices.len,
                part.indices.ptr,
                (uint)part.indices.len
            ),
            .material_slot = part.material_slot,
        };
    }
    return (graphics::Mesh)mesh;
}

<* @param [&inout] renderer *>
fn void drop_mesh(graphics::Renderer* renderer, graphics::Mesh mesh)
{
    Filament* self = renderer.backend;
    filament::Mesh* dropped = (filament::Mesh*)mesh;
    foreach (part : dropped.parts) if (part.buffers) filament_c::destroy_mesh(self.state, part.buffers);
    alloc::free(self.materials.allocator, dropped.parts);
    alloc::free(self.materials.allocator, dropped);
}

<*
 @param [&inout] renderer
 @param [&in] texture
*>
fn graphics::Texture upload_texture(graphics::Renderer* renderer, assets::Texture* texture, bool is_color)
{
    Filament* self = renderer.backend;
    return (graphics::Texture)filament_c::create_texture(
        self.state,
        texture.pixels.ptr,
        texture.width,
        texture.height,
        is_color
    );
}

<* @param [&inout] renderer *>
fn graphics::Texture make_texture(graphics::Renderer* renderer, uint width, uint height)
{
    return (graphics::Texture)filament_c::create_target(((Filament*)renderer.backend).state, width, height);
}

<* @param [&inout] renderer *>
fn void drop_texture(graphics::Renderer* renderer, graphics::Texture texture)
{
    filament_c::destroy_texture(((Filament*)renderer.backend).state, (filament_c::Texture)texture);
}

<*
 @param [&inout] renderer
 @param [&in] shader
*>
fn graphics::Shader upload_shader(graphics::Renderer* renderer, ulong id, assets::Shader* shader) => @pool()
{
    Filament* self = renderer.backend;
    ZString name = string::tformat_zstr("%d", id);
    return (graphics::Shader)filament_c::create_shader(self.state, name, shader.code.ptr, shader.code.len);
}

<* @param [&inout] renderer *>
fn void drop_shader(graphics::Renderer* renderer, graphics::Shader shader)
{
    filament_c::destroy_shader(((Filament*)renderer.backend).state, (filament_c::Shader)shader);
}

<* @param [&inout] renderer *>
fn void begin_scene(graphics::Renderer* renderer)
{
    Filament* self = renderer.backend;
    self.materials.start_scene();
    filament_c::start_lamps(self.state);
    filament_c::start_draws(self.state);
    // Filament has one sun, which is always there. It is off until `add_sun`.
    maths::Quaternion rotation = maths::NO_ROTATION;
    maths::Vector3 black;
    filament_c::set_sun(self.state, (float*)&rotation, (float*)&black, 0);
}

<* @param [&inout] renderer *>
fn void add_sun(graphics::Renderer* renderer, maths::Quaternion rotation, maths::Vector3 color, float intensity)
{
    filament_c::set_sun(((Filament*)renderer.backend).state, (float*)&rotation, (float*)&color, intensity);
}

<* @param [&inout] renderer *>
fn void add_point_light(
    graphics::Renderer* renderer,
    maths::Vector3 position,
    maths::Vector3 color,
    float intensity,
    float range
)
{
    Filament* self = renderer.backend;
    maths::Quaternion rotation = maths::NO_ROTATION;
    filament_c::add_lamp(
        self.state,
        false,
        (float*)&position,
        (float*)&rotation,
        (float*)&color,
        intensity,
        range,
        0
    );
}

<* @param [&inout] renderer *>
fn void add_spot_light(
    graphics::Renderer* renderer,
    maths::Vector3 position,
    maths::Quaternion rotation,
    maths::Vector3 color,
    float intensity,
    float range,
    float angle
)
{
    Filament* self = renderer.backend;
    filament_c::add_lamp(
        self.state,
        true,
        (float*)&position,
        (float*)&rotation,
        (float*)&color,
        intensity,
        range,
        angle
    );
}

<*
 @param [&inout] renderer
 @param [in] materials
 @param [in] transforms
*>
fn void draw(
    graphics::Renderer* renderer,
    graphics::Mesh mesh,
    graphics::Material[] materials,
    components::Transform[] transforms,
    char layer
)
{
    Filament* self = renderer.backend;
    foreach (part : ((filament::Mesh*)mesh).parts)
    {
        if (!part.buffers) continue;
        filament_c::Material material = self.materials.get(&materials[min(part.material_slot, materials.len - 1)]);
        foreach (&transform : transforms)
        {
            filament_c::draw(
                self.state,
                part.buffers,
                material,
                (float*)&transform.position,
                (float*)&transform.rotation,
                (float*)&transform.scale,
                layer
            );
        }
    }
}

<* @param [&inout] renderer *>
fn void end_scene(graphics::Renderer* renderer)
{
    Filament* self = renderer.backend;
    filament_c::end_lamps(self.state);
    filament_c::end_draws(self.state); // Before the materials, which the drawables use.
    self.materials.destroy_unused();
}

<*
 @param [&inout] renderer
 @param [&in] view
*>
fn void begin_view(graphics::Renderer* renderer, graphics::View* view, graphics::Texture target)
{
    filament_c::add_view(
        ((Filament*)renderer.backend).state,
        (filament_c::Texture)target,
        (float*)&view.area,
        view.layers,
        (float*)&view.position,
        (float*)&view.rotation,
        view.field_of_view,
        view.near,
        view.far
    );
}

<* @param [&inout] renderer *>
fn void present(graphics::Renderer* renderer) => filament_c::present(((Filament*)renderer.backend).state);

<*
 Closes Filament, if it is open. The core drops each upload first.

 @param [&inout] self
*>
fn void Filament.close(&self)
{
    self.must_open = false;
    if (!self.state) return;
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
