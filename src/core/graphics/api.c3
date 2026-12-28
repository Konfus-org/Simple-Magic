<* The renderer: the table of functions that a graphics gem can replace. *>
module magic::graphics;
import magic;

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

const graphics::Api DEFAULTS = {
    .init = fn(renderer, backend, window) => false,
    .shutdown = fn(renderer) {},
    .begin_frame = fn(renderer, window) => false,
    .draw_frame = fn(renderer, dt) {},
    .end_frame = fn(renderer) {},
};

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
    // The app calls `init` only when it opens. It calls `shutdown` when it closes, and before that if the command
    // `headless` runs, so a renderer must take a second `shutdown`. To replace the renderer of an open app, call
    // `shutdown` before the load of the new gem and `init` after it, or the old renderer leaks its device.
    graphics::InitFn init;
    graphics::ShutdownFn shutdown;
    graphics::BeginFrameFn begin_frame;
    graphics::DrawFrameFn draw_frame;
    graphics::ShutdownFn end_frame;
}

<* The `Api` of a renderer and the data of its implementation. *>
struct Renderer
{
    graphics::Api api;
    void* backend; // The data of the backend, such as the device of a graphics gem.
}
