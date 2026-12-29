<* The renderer: the table of functions that a graphics gem can replace. *>
module magic::graphics;
import magic;

// --- Constants and faults ---

const graphics::Api DEFAULTS = {
    .init = fn(renderer, backend, window) => false,
    .shutdown = fn(renderer) {},
    .begin_frame = fn(renderer, window) => false,
    .draw_frame = fn(renderer, dt) {},
    .present = fn(renderer) {},
};

// --- Types ---

<* The graphics library that a renderer draws with. *>
enum Backend : char
{
    NONE,
    OPENGL,
    VULKAN,
    D3D11,
    D3D12,
    METAL,
}

<* The functions of a renderer, each of which a graphics gem can replace. *>
struct Api
{
    // The app calls `init` only when it opens. It calls `shutdown` before each close of the window and when the app
    // closes, so a renderer must take a second `shutdown`. To replace the renderer of an open app, call `shutdown`
    // before the load of the new gem and `init` after it, or the old renderer leaks its device.
    graphics::InitFn init;
    graphics::ShutdownFn shutdown;
    graphics::BeginFrameFn begin_frame;
    graphics::DrawFrameFn draw_frame;
    graphics::PresentFn present;
}

<* The `Api` of a renderer and the data of its implementation. *>
struct Renderer
{
    graphics::Api api;
    void* backend; // The data of the backend, such as the device of a graphics gem.
}

<*
 @param [&inout] renderer
 @param [&in] window
*>
alias InitFn = fn bool(graphics::Renderer* renderer, graphics::Backend backend, platform::Window* window);

<* @param [&inout] renderer *>
alias ShutdownFn = fn void(graphics::Renderer* renderer);

<*
 @param [&inout] renderer
 @param [&in] window
 @return "false to skip this frame, such as when the window is minimized"
*>
alias BeginFrameFn = fn bool(graphics::Renderer* renderer, platform::Window* window);

<* @param [&inout] renderer *>
alias DrawFrameFn = fn void(graphics::Renderer* renderer, chrono::Millis dt);

<*
 Shows the frame, then waits until the GPU can take the next one. The main loop thus runs one time for each frame that a
 person sees. The wait must end, also when the GPU is gone.

 @param [&inout] renderer
*>
alias PresentFn = fn void(graphics::Renderer* renderer);
