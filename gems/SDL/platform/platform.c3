<* A gem that implements the platform `Api` with SDL: window, events, input, time and files. *>
module sdl_platform;
import magic, sdl3;

const uint SUBSYSTEMS @private = sdl3::INIT_VIDEO | sdl3::INIT_EVENTS;

<* The data of this gem, which `platform.backend` points at. *>
struct Sdl @private
{
    sdl3::Window window;
    bool running;
    float wheel_steps; // The vertical steps of the wheel since the last pump.
    uint[KeyCode::len] scancode_for_key;
    KeyCode[sdl3::SCANCODE_COUNT] key_for_scancode;
}

<* @param [&out] desc *>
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
            .has_file = &has_file,
            .has_dir = &has_dir,
            .modified_time = &modified_time,
            .read_dir = &read_dir,
            .read_file = &read_file,
        }),
        // The window is in SDL, where the engine cannot keep it across a hot reload.
        reload: WARM);
}

module sdl_platform @private;
import magic, sdl3;

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_load(Application* owner, void** state)
{
    Sdl* sdl = alloc::new(owner.memory.allocator(PLATFORM), Sdl);
    map_keys(sdl);
    owner.platform.backend = sdl;
    if (!sdl3::init_sub_system(SUBSYSTEMS))
    {
        owner.log.error("SDL video and events did not come up: %s", sdl3::get_error());
    }
}

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_unload(Application* owner, void** state)
{
    // A direct call, because the entry of the platform `Api` can already have a different function.
    cleanup(&owner.platform);
    sdl3::quit_sub_system(SUBSYSTEMS);
    alloc::free(owner.memory.allocator(PLATFORM), owner.platform.backend);
    owner.platform.backend = null;
}
