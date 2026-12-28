<* A gem that implements the platform types with SDL: window, events, input, time and files. *>
module sdl_platform;
import magic, sdl3;

const uint SUBSYSTEMS @private = sdl3::INIT_VIDEO | sdl3::INIT_EVENTS;

<* The data of this gem, which `gem.state`, `window.backend` and `input.backend` point at. *>
struct Sdl @private
{
    debug::Log* log; // The log of the app.
    sdl3::Window window;
    bool running;
    float wheel_steps; // The vertical steps of the wheel since the last pump.
    uint[platform::KeyCode::len] scancode_for_key;
    platform::KeyCode[sdl3::SCANCODE_COUNT] key_for_scancode;
}

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "SDL_platform",
        "1.0",
        "SDL platform backend: window, events, input, time and files",
        "Jeremy Hummel",
        requires: { "SDL_base" },
        hooks: { .on_load = &on_load, .on_unload = &on_unload, .on_poll_events = &on_poll_events },
        implements: gems::@implements(
            (platform::WindowApi){
                .open = &open,
                .close = &close,
                .pump = &pump,
                .apply = &apply,
            },
            (platform::InputApi){ .read = &read_input },
            (platform::ClockApi){ .sleep = &sleep, .timestamp = &timestamp, .datetime = &datetime },
            (platform::FilesApi){
                .copy_file = &copy_file,
                .delete_file = &delete_file,
                .move_file = &move_file,
                .has_file = &has_file,
                .has_dir = &has_dir,
                .create_dir = &create_dir,
                .delete_dir = &delete_dir,
                .modified_time = &modified_time,
                .read_dir = &read_dir,
                .read_file = &read_file,
                .write_file = &write_file,
            }
        ),
        // The window is in SDL, where the engine cannot keep it across a hot reload.
        reload: WARM
    );
}

module sdl_platform @private;
import magic, sdl3;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    Sdl* sdl = alloc::new(gem.owner.memory.allocator(PLATFORM), Sdl);
    sdl.log = &gem.owner.log;
    sdl.map_keys();
    gem.state = sdl;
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
    ((Sdl*)gem.state).destroy_window();
    // A gem that took over the window or the input has its own data there.
    if (gem.owner.window.backend == gem.state)
    {
        gem.owner.window.native = null;
        gem.owner.window.title = {}; // SDL freed it with the window.
        gem.owner.window.backend = null;
    }
    if (gem.owner.input.backend == gem.state) gem.owner.input.backend = null;
    sdl3::quit_sub_system(SUBSYSTEMS);
    alloc::free(gem.owner.memory.allocator(PLATFORM), gem.state);
    gem.state = null;
}
