<*
 The renderer: what a render backend can do is a table of function pointers a
 graphics gem implements. Every entry is handed the `Renderer` it is called
 on, and through it the log and whatever the backend keeps in `backend`.
*>
module magic::graphics;
import magic;

enum Backend : char
{
    NONE,
    OPENGL,
    VULKAN,
    D3D11,
    D3D12,
    METAL,
}

<*
 @param [&inout] renderer
 @param [&in] platform
*>
alias InitFn = fn bool(Renderer* renderer, Backend backend, platform::State* platform);

<* @param [&inout] renderer *>
alias ShutdownFn = fn void(Renderer* renderer);

<*
 @param [&inout] renderer
 @param [&in] platform
 @return "false to skip this frame (a minimized window, a swapchain not ready)"
*>
alias BeginFrameFn = fn bool(Renderer* renderer, platform::State* platform);

<* @param [&inout] renderer *>
alias DrawFrameFn = fn void(Renderer* renderer, Millis dt);

struct Api
{
    InitFn init;
    ShutdownFn shutdown;
    BeginFrameFn begin_frame;
    DrawFrameFn draw_frame;
    ShutdownFn end_frame;
}

const Api DEFAULTS = {
    .init = fn (renderer, backend, platform) => false,
    .shutdown = fn (renderer) {},
    .begin_frame = fn (renderer, platform) => false,
    .draw_frame = fn (renderer, dt) {},
    .end_frame = fn (renderer) {},
};

<* The render Api and what its implementation needs. The app owns one. *>
struct Renderer
{
    Api api;
    Log* log;      // Where the backend logs. Not owned.
    void* backend; // The backend's own: a graphics gem's device and such.
}
