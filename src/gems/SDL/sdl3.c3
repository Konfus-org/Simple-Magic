<*
 The slice of SDL3 the SDL gems use. Hand-written, with the struct layouts
 checked at compile time against the sizes and offsets SDL 3.4's headers
 report, so a mismatch is a build error rather than a corrupted event.
*>
module sdl3;

typedef Window = void*;
typedef GpuDevice = void*;
typedef GpuCommandBuffer = void*;
typedef GpuTexture = void*;
typedef GpuRenderPass = void*;
typedef IoStream = void*;
alias Time = long;

const uint INIT_VIDEO = 0x20;
const uint INIT_EVENTS = 0x4000;

const ulong WINDOW_FULLSCREEN = 0x1;
const ulong WINDOW_RESIZABLE = 0x20;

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

struct DateTime
{
    CInt year, month, day, hour, minute, second, nanosecond, day_of_week, utc_offset;
}
$assert DateTime::size == 36;

constset PathType : CInt
{
    NONE,
    FILE,
    DIRECTORY,
    OTHER,
}

struct PathInfo
{
    PathType type;
    ulong size;
    Time create_time;
    Time modify_time;
    Time access_time;
}
$assert PathInfo::size == 40;

const uint GPU_SHADERFORMAT_SPIRV = 1 << 1;
const uint GPU_SHADERFORMAT_DXIL = 1 << 3;
const uint GPU_SHADERFORMAT_MSL = 1 << 4;

constset GpuLoadOp : CInt
{
    LOAD,
    CLEAR,
    DONT_CARE
}
constset GpuStoreOp : CInt
{
    STORE,
    DONT_CARE,
    RESOLVE,
    RESOLVE_AND_STORE
}

struct FColor
{
    float r, g, b, a;
}

struct GpuColorTargetInfo
{
    GpuTexture texture;
    uint mip_level;
    uint layer_or_depth_plane;
    FColor clear_color;
    GpuLoadOp load_op;
    GpuStoreOp store_op;
    GpuTexture resolve_texture;
    uint resolve_mip_level;
    uint resolve_layer;
    bool cycle;
    bool cycle_resolve_texture;
    char padding1, padding2;
}
$assert GpuColorTargetInfo::size == 64;
$assert GpuColorTargetInfo::members[3].offset == 16 &&& GpuColorTargetInfo::members[4].offset == 32;
$assert GpuColorTargetInfo::members[6].offset == 40 &&& GpuColorTargetInfo::members[9].offset == 56;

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
extern fn void free(void* mem) @cname("SDL_free");

// Logging
extern fn void set_log_priorities(LogPriority priority) @cname("SDL_SetLogPriorities");
extern fn void set_log_output_function(LogOutputFunction callback, void* userdata) @cname("SDL_SetLogOutputFunction");
extern fn LogOutputFunction get_default_log_output_function() @cname("SDL_GetDefaultLogOutputFunction");

// Windows
extern fn Window create_window(ZString title, CInt w, CInt h, ulong flags) @cname("SDL_CreateWindow");
extern fn void destroy_window(Window window) @cname("SDL_DestroyWindow");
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
extern fn ulong get_ticks_ns() @cname("SDL_GetTicksNS");
extern fn bool get_current_time(Time* ticks) @cname("SDL_GetCurrentTime");
extern fn bool time_to_date_time(Time ticks, DateTime* dt, bool local_time) @cname("SDL_TimeToDateTime");

// Files
extern fn bool copy_file(ZString oldpath, ZString newpath) @cname("SDL_CopyFile");
extern fn bool remove_path(ZString path) @cname("SDL_RemovePath");
extern fn bool create_directory(ZString path) @cname("SDL_CreateDirectory");
extern fn bool rename_path(ZString oldpath, ZString newpath) @cname("SDL_RenamePath");
extern fn bool get_path_info(ZString path, PathInfo* info) @cname("SDL_GetPathInfo");
extern fn ZString* glob_directory(ZString path, ZString pattern, uint flags, CInt* count) @cname("SDL_GlobDirectory");
extern fn void* load_file(ZString file, usz* datasize) @cname("SDL_LoadFile");
extern fn IoStream io_from_file(ZString file, ZString mode) @cname("SDL_IOFromFile");
extern fn usz write_io(IoStream stream, void* data, usz size) @cname("SDL_WriteIO");
extern fn bool close_io(IoStream stream) @cname("SDL_CloseIO");

// GPU
extern fn GpuDevice create_gpu_device(uint format_flags, bool debug_mode, ZString name) @cname("SDL_CreateGPUDevice");
extern fn void destroy_gpu_device(GpuDevice device) @cname("SDL_DestroyGPUDevice");
extern fn ZString get_gpu_device_driver(GpuDevice device) @cname("SDL_GetGPUDeviceDriver");
extern fn bool claim_window_for_gpu_device(GpuDevice device, Window window) @cname("SDL_ClaimWindowForGPUDevice");
extern fn void release_window_from_gpu_device(GpuDevice device, Window window) @cname("SDL_ReleaseWindowFromGPUDevice");
extern fn GpuCommandBuffer acquire_gpu_command_buffer(GpuDevice device) @cname("SDL_AcquireGPUCommandBuffer");
extern fn bool wait_and_acquire_gpu_swapchain_texture(
    GpuCommandBuffer cmd,
    Window window,
    GpuTexture* texture,
    uint* w,
    uint* h
) @cname("SDL_WaitAndAcquireGPUSwapchainTexture");
extern fn bool cancel_gpu_command_buffer(GpuCommandBuffer cmd) @cname("SDL_CancelGPUCommandBuffer");
extern fn bool submit_gpu_command_buffer(GpuCommandBuffer cmd) @cname("SDL_SubmitGPUCommandBuffer");
extern fn GpuRenderPass begin_gpu_render_pass(
    GpuCommandBuffer cmd,
    GpuColorTargetInfo* color_targets,
    uint count,
    void* depth_stencil
) @cname("SDL_BeginGPURenderPass");
extern fn void end_gpu_render_pass(GpuRenderPass pass) @cname("SDL_EndGPURenderPass");
