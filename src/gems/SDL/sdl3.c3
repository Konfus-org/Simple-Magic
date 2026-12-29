<*
 The slice of SDL3 the SDL gems use. Hand-written, with the struct layouts
 checked at compile time against the sizes and offsets SDL 3.4's headers
 report, so a mismatch is a build error rather than a corrupted event.
*>
module sdl3;

typedef Window = void*;
typedef PropertiesId = uint;

const uint INIT_VIDEO = 0x20;
const uint INIT_EVENTS = 0x4000;

const ulong WINDOW_FULLSCREEN = 0x1;
const ulong WINDOW_RESIZABLE = 0x20;

const ZString PROP_WINDOW_COCOA_WINDOW_POINTER = "SDL.window.cocoa.window";
const ZString PROP_WINDOW_WAYLAND_DISPLAY_POINTER = "SDL.window.wayland.display";
const ZString PROP_WINDOW_WAYLAND_SURFACE_POINTER = "SDL.window.wayland.surface";
const ZString PROP_WINDOW_WIN32_HWND_POINTER = "SDL.window.win32.hwnd";
const ZString PROP_WINDOW_X11_DISPLAY_POINTER = "SDL.window.x11.display";
const ZString PROP_WINDOW_X11_WINDOW_NUMBER = "SDL.window.x11.window";

constset EventType : uint
{
    QUIT = 0x100,
    WINDOW_SHOWN = 0x202,
    WINDOW_RESIZED = 0x206,
    WINDOW_MINIMIZED = 0x209,
    WINDOW_CLOSE_REQUESTED = 0x210,
    WINDOW_DESTROYED = 0x219,
    KEY_DOWN = 0x300,
    KEY_UP = 0x301,
    KEYBOARD_ADDED = 0x305,
    KEYBOARD_REMOVED = 0x306,
    MOUSE_MOTION = 0x400,
    MOUSE_BUTTON_DOWN = 0x401,
    MOUSE_BUTTON_UP = 0x402,
    MOUSE_WHEEL = 0x403,
    MOUSE_ADDED = 0x404,
    MOUSE_REMOVED = 0x405,
}

struct CommonEvent
{
    EventType type;
    uint reserved;
    ulong timestamp;
}

struct WindowEvent
{
    inline CommonEvent common;
    uint window_id;
    int data1;
    int data2;
}

struct KeyboardEvent
{
    inline CommonEvent common;
    uint window_id;
    uint which;
    uint scancode;
    uint key;
    ushort mod;
    ushort raw;
    bool down;
    bool repeat;
}

struct MouseMotionEvent
{
    inline CommonEvent common;
    uint window_id;
    uint which;
    uint state;
    float x, y;
    float xrel, yrel;
}

struct MouseButtonEvent
{
    inline CommonEvent common;
    uint window_id;
    uint which;
    char button;
    bool down;
    char clicks;
    char padding;
    float x, y;
}

struct MouseWheelEvent
{
    inline CommonEvent common;
    uint window_id;
    uint which;
    float x, y;
    uint direction;
    float mouse_x, mouse_y;
    int integer_x, integer_y;
}

union Event
{
    EventType type;
    CommonEvent common;
    WindowEvent window;
    KeyboardEvent key;
    MouseMotionEvent motion;
    MouseButtonEvent button;
    MouseWheelEvent wheel;
    char[128] padding;
}

$assert Event::size == 128;
$assert WindowEvent::members[2].offset == 20 &&& WindowEvent::members[3].offset == 24;
$assert KeyboardEvent::members[3].offset == 24;
$assert MouseButtonEvent::members[3].offset == 24;
$assert MouseMotionEvent::members[4].offset == 28 &&& MouseMotionEvent::members[6].offset == 36;
$assert MouseWheelEvent::members[3].offset == 24 &&& MouseWheelEvent::members[4].offset == 28;

constset LogPriority : CInt
{
    INVALID,
    TRACE,
    VERBOSE,
    DEBUG,
    INFO,
    WARN,
    ERROR,
    CRITICAL,
}

constset LogCategory : CInt
{
    APPLICATION = 0,
    ERROR = 1,
    SYSTEM = 3,
    AUDIO = 4,
    VIDEO = 5,
    RENDER = 6,
    INPUT = 7,
    GPU = 9,
}

<* SDL passes any int as the category: LogCategory names the ones it defines. *>
alias LogOutputFunction = fn void(void* userdata, LogCategory category, LogPriority priority, ZString message);
alias MallocFunc = fn void* (usz size);
alias CallocFunc = fn void* (usz nmemb, usz size);
alias ReallocFunc = fn void* (void* mem, usz size);
alias FreeFunc = fn void(void* mem);

const char BUTTON_LEFT = 1;
const char BUTTON_MIDDLE = 2;
const char BUTTON_RIGHT = 3;
const char BUTTON_X1 = 4;
const char BUTTON_X2 = 5;
macro uint button_mask(char button) => 1u << (button - 1);

const uint SCANCODE_COUNT = 512;

const uint PIXELFORMAT_RGBA32 = 0x16762004; // On a little-endian machine, which each system of Magic is.

struct Surface
{
    uint flags;
    uint format;
    CInt w;
    CInt h;
    CInt pitch;
    void* pixels;
    CInt refcount;
    void* reserved;
}

typedef IoStream = void*;

// Init
extern fn bool init(uint flags) @cname("SDL_Init");
extern fn void quit() @cname("SDL_Quit");
extern fn bool init_sub_system(uint flags) @cname("SDL_InitSubSystem");
extern fn void quit_sub_system(uint flags) @cname("SDL_QuitSubSystem");
extern fn uint was_init(uint flags) @cname("SDL_WasInit");
extern fn ZString get_error() @cname("SDL_GetError");

// Memory
extern fn bool set_memory_functions(
    MallocFunc malloc,
    CallocFunc calloc,
    ReallocFunc realloc,
    FreeFunc free
) @cname("SDL_SetMemoryFunctions");
extern fn CInt get_num_allocations() @cname("SDL_GetNumAllocations");

// Logging
extern fn void set_log_priorities(LogPriority priority) @cname("SDL_SetLogPriorities");
extern fn void set_log_output_function(LogOutputFunction callback, void* userdata) @cname("SDL_SetLogOutputFunction");
extern fn LogOutputFunction get_default_log_output_function() @cname("SDL_GetDefaultLogOutputFunction");

// Windows
extern fn Window create_window(ZString title, CInt w, CInt h, ulong flags) @cname("SDL_CreateWindow");
extern fn void destroy_window(Window window) @cname("SDL_DestroyWindow");
extern fn PropertiesId get_window_properties(Window window) @cname("SDL_GetWindowProperties");
extern fn void* get_pointer_property(
    PropertiesId props,
    ZString name,
    void* default_value
) @cname("SDL_GetPointerProperty");
extern fn long get_number_property(
    PropertiesId props,
    ZString name,
    long default_value
) @cname("SDL_GetNumberProperty");
extern fn bool get_window_size(Window window, CInt* w, CInt* h) @cname("SDL_GetWindowSize");
extern fn bool set_window_size(Window window, CInt w, CInt h) @cname("SDL_SetWindowSize");
extern fn ZString get_window_title(Window window) @cname("SDL_GetWindowTitle");
extern fn bool set_window_title(Window window, ZString title) @cname("SDL_SetWindowTitle");
extern fn ulong get_window_flags(Window window) @cname("SDL_GetWindowFlags");
extern fn bool set_window_fullscreen(Window window, bool fullscreen) @cname("SDL_SetWindowFullscreen");

// Events and input
extern fn bool poll_event(Event* event) @cname("SDL_PollEvent");
extern fn bool* get_keyboard_state(CInt* numkeys) @cname("SDL_GetKeyboardState");
extern fn uint get_mouse_state(float* x, float* y) @cname("SDL_GetMouseState");

// Time
extern fn void delay_ns(ulong ns) @cname("SDL_DelayNS");

// Pictures
extern fn IoStream io_from_const_mem(void* mem, usz size) @cname("SDL_IOFromConstMem");
extern fn Surface* load_surface_io(IoStream src, bool closeio) @cname("SDL_LoadSurface_IO");
extern fn Surface* convert_surface(Surface* surface, uint format) @cname("SDL_ConvertSurface");
extern fn void destroy_surface(Surface* surface) @cname("SDL_DestroySurface");
