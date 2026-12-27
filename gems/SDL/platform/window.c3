module sdl_platform;
import magic, sdl3;

const String DEFAULT_TITLE = "Magic";
const CInt DEFAULT_WIDTH = 1280;
const CInt DEFAULT_HEIGHT = 720;

sdl3::Window window @private;
bool running @private = true;

<* @param [&inout] state *>
fn bool setup(platform::State* state)
{
	if (window)
	{
		log::warn("SDL platform set up twice; ignoring the second setup.");
		return true;
	}
	if (!sdl3::was_init(sdl3::INIT_VIDEO))
	{
		log::error("SDL video is not up, so no window can open: %s", sdl3::get_error());
		return false;
	}

	String title = state.window.title ?: state.name ?: DEFAULT_TITLE;
	CInt width = DEFAULT_WIDTH;
	CInt height = DEFAULT_HEIGHT;
	if (state.window.size.width > 0 && state.window.size.height > 0)
	{
		width = (CInt)state.window.size.width;
		height = (CInt)state.window.size.height;
	}

	@pool()
	{
		window = sdl3::create_window(title.zstr_tcopy(), width, height, sdl3::WINDOW_RESIZABLE);
	};
	if (!window)
	{
		log::error("SDL_CreateWindow failed: %s", sdl3::get_error());
		return false;
	}
	state.native_window = (void*)window;
	running = true;
	return true;
}

fn void cleanup()
{
	if (!window) return;
	sdl3::destroy_window(window);
	window = {};
	// No SDL_Quit: the library is SDL_base's to put down.
}

<*
 The window and input as they are now. With no window open there is nothing
 to run: false, as with no platform at all.

 @param [&out] state
*>
fn bool pump(platform::State* state)
{
	if (!window) return false;
	CInt width, height;
	sdl3::get_window_size(window, &width, &height);
	state.window.title = sdl3::get_window_title(window).str_view();
	state.window.size = { (uint)width, (uint)height };
	state.window.mode = sdl3::get_window_flags(window) & sdl3::WINDOW_FULLSCREEN ? FULLSCREEN : WINDOWED;
	state.native_window = (void*)window;
	gather_input(&state.input, (uint)width);
	return running;
}

<* @param [&in] state *>
fn bool apply_window(platform::State* state)
{
	if (!window) return false;
	if (state.window.title)
	{
		@pool() { sdl3::set_window_title(window, state.window.title.zstr_tcopy()); };
	}
	if (state.window.size.width > 0 && state.window.size.height > 0)
	{
		sdl3::set_window_size(window, (CInt)state.window.size.width, (CInt)state.window.size.height);
	}
	sdl3::set_window_fullscreen(window, state.window.mode == FULLSCREEN);
	return true;
}

fn void stop_running() => running = false;
