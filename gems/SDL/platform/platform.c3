<* SDL platform backend: window, events, input, time and files. *>
module sdl_platform;
import magic, sdl3;

const uint SUBSYSTEMS = sdl3::INIT_VIDEO | sdl3::INIT_EVENTS;

<* What this gem keeps for the platform it implements: `platform.backend`. *>
struct Sdl
{
    sdl3::Window window;
    bool running;
    float wheel_steps; // Vertical wheel steps since the last pump.
    uint[KeyCode::len] scancode_for_key;
    KeyCode[sdl3::SCANCODE_COUNT] key_for_scancode;
}

<* @param [&inout] owner *>
fn void on_load(App* owner, void** state)
{
    Sdl* sdl = alloc::new(owner.memory.allocator(PLATFORM), Sdl);
    sdl.map_keys();
    owner.platform.backend = sdl;
    if (!sdl3::init_sub_system(SUBSYSTEMS))
    {
        owner.log.error("SDL video and events did not come up: %s", sdl3::get_error());
    }
}

<* @param [&inout] owner *>
fn void on_unload(App* owner, void** state)
{
    // Called directly, not through the platform Api: by unload time it may
    // already point elsewhere.
    cleanup(&owner.platform);
    sdl3::quit_sub_system(SUBSYSTEMS);
    alloc::free(owner.memory.allocator(PLATFORM), owner.platform.backend);
    owner.platform.backend = null;
}

fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(desc, abi, "SDL_platform", "1.0",
        "SDL platform backend: window, events, input, time and files", "Jeremy Hummel",
        requires: { "SDL_base" },
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        implements: gems::@implements((platform::Api){
            .setup = &setup,
            .cleanup = &cleanup,
            .poll_event = &poll_event,
            .pump = &pump,
            .set_window = &set_window,
            .sleep = &sleep,
            .timestamp = &timestamp,
            .datetime = &datetime,
            .copy_file = &copy_file,
            .delete_file = &delete_file,
            .move_file = &move_file,
            .file_exists = &file_exists,
            .dir_exists = &dir_exists,
            .modified_time = &modified_time,
            .read_dir = &read_dir,
            .read_file = &read_file,
        }),
        // The window lives in SDL, out of the engine's reach.
        reload: WARM);
}
