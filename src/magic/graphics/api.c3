<* The renderer: the table of functions that a graphics gem can replace. *>
module magic::graphics;
import magic;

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
 @return "false to skip this frame, such as when the window is minimized"
*>
alias BeginFrameFn = fn bool(Renderer* renderer, platform::State* platform);

<* @param [&inout] renderer *>
alias DrawFrameFn = fn void(Renderer* renderer, Millis dt);

const Api DEFAULTS = {
    .init = fn (renderer, backend, platform) => false,
    .shutdown = fn (renderer) {},
    .begin_frame = fn (renderer, platform) => false,
    .draw_frame = fn (renderer, dt) {},
    .end_frame = fn (renderer) {},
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
    InitFn init;
    ShutdownFn shutdown;
    BeginFrameFn begin_frame;
    DrawFrameFn draw_frame;
    ShutdownFn end_frame;
}

<* The `Api` of a renderer and the data of its implementation. *>
struct Renderer
{
    Api api;
    Log* log;      // The backend logs here. Not owned.
    void* backend; // The data of the backend, such as the device of a graphics gem.
}
