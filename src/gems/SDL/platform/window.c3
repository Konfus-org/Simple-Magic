<* The SDL window. *>
module sdl_platform @private;
import sdl3, magic;

// --- Constants and faults ---

const CInt DEFAULT_WIDTH = 1280;

const CInt DEFAULT_HEIGHT = 720;

// --- Private API ---

<* @param [&inout] window *>
fn bool open(platform::Window* window)
{
    Sdl* sdl = window.backend;
    if (sdl.window)
    {
        sdl.log.warn("The SDL window opened twice; ignoring the second time.");
        return true;
    }
    if (!sdl3::was_init(sdl3::INIT_VIDEO))
    {
        sdl.log.error("SDL video is not up, so no window can open: %s", sdl3::get_error());
        return false;
    }

    CInt width = DEFAULT_WIDTH;
    CInt height = DEFAULT_HEIGHT;
    if (window.size.width > 0 && window.size.height > 0)
    {
        width = (CInt)window.size.width;
        height = (CInt)window.size.height;
    }

    ulong flags = sdl3::WINDOW_RESIZABLE;
    if (window.mode == FULLSCREEN) flags |= sdl3::WINDOW_FULLSCREEN;
    @pool()
    {
        sdl.window = sdl3::create_window(window.title.zstr_tcopy(), width, height, flags);
    };
    if (!sdl.window)
    {
        sdl.log.error("SDL_CreateWindow failed: %s", sdl3::get_error());
        return false;
    }
    window.native = native_of(sdl.window);
    sdl.known_mode = window.mode;
    sdl.is_running = true;
    return true;
}

<* @param [&inout] window *>
fn void close(platform::Window* window)
{
    ((Sdl*)window.backend).destroy_window();
    window.native = {};
    window.title = {}; // SDL owned the text, and freed it with the window.
}

<*
 Copies the window of SDL into the fields of `window`.

 @param [&inout] window
 @return "false if no window is open, as the default does"
*>
fn bool pump(platform::Window* window)
{
    Sdl* sdl = window.backend;
    if (!sdl.window) return false;
    CInt width;
    CInt height;
    sdl3::get_window_size(sdl.window, &width, &height);
    window.title = sdl3::get_window_title(sdl.window).str_view();
    window.size = { (uint)width, (uint)height };
    sdl.known_size = window.size;
    window.mode = sdl3::get_window_flags(sdl.window) & sdl3::WINDOW_FULLSCREEN ? FULLSCREEN : WINDOWED;
    sdl.known_mode = window.mode;
    return sdl.is_running;
}

<* @param [&inout] window *>
fn bool apply(platform::Window* window)
{
    Sdl* sdl = window.backend;
    sdl3::Window target = sdl.window;
    if (!target) return false;
    if (window.title)
    {
        @pool()
        {
            sdl3::set_window_title(target, window.title.zstr_tcopy());
        };
    }

    // A size that did not change is not a request. So a return from fullscreen gives the window its old size and
    // not the size of the screen, and a request for exactly the size of the screen has no effect.
    maths::Size size = window.size;
    maths::Size known = sdl.known_size;
    bool is_resized = size.width > 0 && size.height > 0 && (size.width != known.width || size.height != known.height);

    // The same for the mode, or a new title stops a change to fullscreen that the system did not complete.
    bool has_new_mode = window.mode != sdl.known_mode;
    sdl.known_mode = window.mode;

    // SDL takes a size only while the window is not fullscreen.
    if ((window.mode == WINDOWED && has_new_mode) || is_resized)
    {
        sdl3::set_window_fullscreen(target, false);
    }
    if (is_resized)
    {
        sdl3::set_window_size(target, (CInt)size.width, (CInt)size.height);
    }
    if (window.mode == FULLSCREEN && (has_new_mode || is_resized)) sdl3::set_window_fullscreen(target, true);
    if (is_resized) sdl.known_size = size;
    return true;
}

<*
 Destroys the window, if it is open. There is no SDL_Quit, because the SDL_base gem owns the library.

 @param [&inout] self
*>
fn void Sdl.destroy_window(&self)
{
    if (!self.window) return;
    sdl3::destroy_window(self.window);
    self.window = {};
}

<* Asks SDL for the window of the operating system. The dummy driver of SDL has none. *>
fn platform::NativeWindow native_of(sdl3::Window window)
{
    PropertiesId known = sdl3::get_window_properties(window);
    void* hwnd = sdl3::get_pointer_property(known, sdl3::PROP_WINDOW_WIN32_HWND_POINTER, null);
    if (hwnd) return { .handle = hwnd, .system = WIN32 };
    void* cocoa = sdl3::get_pointer_property(known, sdl3::PROP_WINDOW_COCOA_WINDOW_POINTER, null);
    if (cocoa) return { .handle = cocoa, .system = COCOA };
    void* surface = sdl3::get_pointer_property(known, sdl3::PROP_WINDOW_WAYLAND_SURFACE_POINTER, null);
    if (surface)
    {
        void* display = sdl3::get_pointer_property(known, sdl3::PROP_WINDOW_WAYLAND_DISPLAY_POINTER, null);
        return { .handle = surface, .display = display, .system = WAYLAND };
    }
    long x11 = sdl3::get_number_property(known, sdl3::PROP_WINDOW_X11_WINDOW_NUMBER, 0);
    if (x11)
    {
        void* display = sdl3::get_pointer_property(known, sdl3::PROP_WINDOW_X11_DISPLAY_POINTER, null);
        return { .handle = (void*)(uptr)x11, .display = display, .system = X11 };
    }
    return {};
}
