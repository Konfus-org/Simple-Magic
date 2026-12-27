<* The SDL window. *>
module sdl_platform;
import magic, sdl3;

const String DEFAULT_TITLE = "Magic";

const CInt DEFAULT_WIDTH = 1280;

const CInt DEFAULT_HEIGHT = 720;

<* @param [&inout] platform *>
fn bool setup(Platform* platform)
{
    Sdl* sdl = platform.backend;
    platform::State* state = &platform.state;
    if (sdl.window)
    {
        platform.log.warn("SDL platform set up twice; ignoring the second setup.");
        return true;
    }
    if (!sdl3::was_init(sdl3::INIT_VIDEO))
    {
        platform.log.error("SDL video is not up, so no window can open: %s", sdl3::get_error());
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
        sdl.window = sdl3::create_window(title.zstr_tcopy(), width, height, sdl3::WINDOW_RESIZABLE);
    };
    if (!sdl.window)
    {
        platform.log.error("SDL_CreateWindow failed: %s", sdl3::get_error());
        return false;
    }
    state.native_window = (void*)sdl.window;
    sdl.running = true;
    return true;
}

<* @param [&inout] platform *>
fn void cleanup(Platform* platform)
{
    Sdl* sdl = platform.backend;
    if (!sdl.window) return;
    sdl3::destroy_window(sdl.window);
    sdl.window = {};
    platform.state.native_window = null;
    // No SDL_Quit: the library is SDL_base's to put down.
}

<*
 The window and input as they are now. With no window open there is nothing
 to run: false, as with no platform at all.

 @param [&inout] platform
*>
fn bool pump(Platform* platform)
{
    Sdl* sdl = platform.backend;
    platform::State* state = &platform.state;
    sdl3::Window window = sdl.window;
    if (!window) return false;
    CInt width, height;
    sdl3::get_window_size(window, &width, &height);
    state.window.title = sdl3::get_window_title(window).str_view();
    state.window.size = { (uint)width, (uint)height };
    state.window.mode = sdl3::get_window_flags(window) & sdl3::WINDOW_FULLSCREEN ? FULLSCREEN : WINDOWED;
    state.native_window = (void*)window;
    sdl.gather_input(&state.input, (uint)width);
    return sdl.running;
}

<* @param [&inout] platform *>
fn bool set_window(Platform* platform)
{
    platform::State* state = &platform.state;
    sdl3::Window window = ((Sdl*)platform.backend).window;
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
