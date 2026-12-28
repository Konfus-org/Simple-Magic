<* A gem that implements the platform types with SDL: window, events, input, time and files. *>
module sdl_platform;
import magic, sdl3;

const uint SUBSYSTEMS @private = sdl3::INIT_VIDEO | sdl3::INIT_EVENTS;

<* The data of this gem, which `window.backend` and `input.backend` point at. *>
struct Sdl @private
{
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
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        implements: gems::@implements(
            (platform::WindowApi){
                .open = &open,
                .close = &close,
                .poll_event = &poll_event,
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
                .modified_time = &modified_time,
                .read_dir = &read_dir,
                .read_file = &read_file,
            }
        ),
        // The window is in SDL, where the engine cannot keep it across a hot reload.
        reload: WARM
    );
}

module sdl_platform @private;
import magic, sdl3;

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_load(app::Application* owner, void** state)
{
    Sdl* sdl = alloc::new(owner.memory.allocator(PLATFORM), Sdl);
    sdl.map_keys();
    owner.window.backend = sdl;
    owner.input.backend = sdl;
    if (!sdl3::init_sub_system(SUBSYSTEMS))
    {
        owner.log.error("SDL video and events did not come up: %s", sdl3::get_error());
    }
}

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_unload(app::Application* owner, void** state)
{
    // A direct call, because the entry of the `WindowApi` can already have a different function.
    close(&owner.window);
    sdl3::quit_sub_system(SUBSYSTEMS);
    alloc::free(owner.memory.allocator(PLATFORM), owner.window.backend);
    owner.window.backend = null;
    owner.input.backend = null;
}
