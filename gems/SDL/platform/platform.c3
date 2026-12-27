<* SDL platform backend: window, events, input, time and files. *>
module sdl_platform;
import magic, sdl3;

const uint SUBSYSTEMS = sdl3::INIT_VIDEO | sdl3::INIT_EVENTS;

<* @param [&in] owner *>
fn void on_load(App* owner)
{
	map_keys();
	if (!sdl3::init_sub_system(SUBSYSTEMS)) log::error("SDL video and events did not come up: %s", sdl3::get_error());
}

<* @param [&in] owner *>
fn void on_unload(App* owner)
{
	// Called directly, not through the platform Api: by unload time it may
	// already point elsewhere.
	cleanup();
	sdl3::quit_sub_system(SUBSYSTEMS);
}

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "SDL_platform", "1.0", "SDL platform backend: window, events, input, time and files", "Jeremy Hummel",
		requires: { "SDL_base" },
		hooks: { .on_load = &on_load, .on_unload = &on_unload },
		implements: gems::@implements((platform::Api){
			.setup = &setup,
			.cleanup = &cleanup,
			.poll_event = &poll_event,
			.pump = &pump,
			.apply_window = &apply_window,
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
		// The window lives in this library and in SDL, out of the engine's reach.
		reload: WARM);
	return &desc;
}
