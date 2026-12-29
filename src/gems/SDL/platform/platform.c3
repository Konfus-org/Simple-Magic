<* A gem that implements the platform types with SDL: window, events, input and sleep. *>
module sdl_platform;
import sdl3, magic;

// --- Constants and faults ---

const uint SUBSYSTEMS @private = sdl3::INIT_VIDEO | sdl3::INIT_EVENTS;

// --- Types ---

<* The data of this gem, which `gem.state`, `window.backend` and `input.backend` point at. *>
struct Sdl @private
{
    debug::Log* log; // The log of the app.
    sdl3::Window window;
    maths::Size known_size; // The size that the last pump read or the last `apply` set.
    platform::WindowMode known_mode; // As `known_size`.
    float wheel_steps; // The vertical steps of the wheel since the last pump.
    uint[platform::KeyCode::len] scancode_for_key;
    platform::KeyCode[sdl3::SCANCODE_COUNT] key_for_scancode;
    bool running;
}

// --- Public API ---

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "SDL_platform",
        "1.0",
        "SDL platform backend: window, events, input and sleep",
        "Jeremy Hummel",
        requires: { "SDL_base" },
        hooks: { .on_load = &on_load, .on_unload = &on_unload, .on_update = &on_update },
        implements: gems::@implements(
            (platform::WindowApi){
                .open = &open,
                .close = &close,
                .pump = &pump,
                .apply = &apply,
            },
            (platform::InputApi){ .read = &read_input },
            (platform::ClockApi){ .sleep = &sleep }
        ),
        state: gems::@state(Sdl),
        // The window is in SDL, where the engine cannot keep it across a hot reload.
        reload: WARM
    );
}

// --- Private API ---

module sdl_platform @private;
import sdl3, magic;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    Sdl* sdl = gem.state;
    sdl.log = &gem.owner.log;
    sdl.map_keys();
    gem.owner.window.backend = sdl;
    gem.owner.input.backend = sdl;
    if (!sdl3::init_sub_system(SUBSYSTEMS))
    {
        gem.owner.log.error("SDL video and events did not come up: %s", sdl3::get_error());
    }
}

<* @param [&inout] gem *>
fn void on_unload(gems::Gem* gem)
{
    Sdl* sdl = gem.state;
    // Not `close_window`: a different gem can have the `Api` of the window while the renderer still draws on this one.
    if (sdl.window)
    {
        gem.owner.renderer.api.shutdown(&gem.owner.renderer);
        sdl.destroy_window();
        gem.owner.window.title = {}; // SDL freed it with the window.
    }

    // A gem that took over the window or the input has its own data there.
    if (gem.owner.window.backend == gem.state)
    {
        gem.owner.window.native = {};
        gem.owner.window.backend = null;
    }

    if (gem.owner.input.backend == gem.state) gem.owner.input.backend = null;
    sdl3::quit_sub_system(SUBSYSTEMS);
}
