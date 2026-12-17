<*
 The renderer: a render backend gem fills `RenderApi`; the engine drives a
 begin / draw / end frame through it.
*>
module magic::render;
import magic, magic::platform;

enum RendererBackend : char
{
	NONE,
	OPENGL,
	VULKAN,
	D3D11,
	D3D12,
	METAL,
}

<* @param [&in] platform *>
alias InitFn = fn bool(RendererBackend backend, PlatformState* platform);
alias ShutdownFn = fn void();
<* @param [&in] platform *>
alias BeginFrameFn = fn bool(PlatformState* platform);
alias DrawFrameFn = fn void(Millis dt);
alias EndFrameFn = fn void();

struct RenderApi
{
	InitFn init;
	ShutdownFn shutdown;
	BeginFrameFn begin_frame;
	DrawFrameFn draw_frame;
	EndFrameFn end_frame;
}

const RenderApi DEFAULTS = {
	.init = fn (backend, platform) => false,
	.shutdown = fn () {},
	.begin_frame = fn (platform) => false,
	.draw_frame = fn (dt) {},
	.end_frame = fn () {},
};

RenderApi own_api @private = DEFAULTS;
RenderApi* api @private = &own_api;

fn RenderApi* current() => api;
<* @param [inout] table : "null for this image's own" *>
fn void use(RenderApi* table) => api = table ?: &own_api;

<* @param [&in] platform *>
fn bool init(RendererBackend backend, PlatformState* platform) => api.init(backend, platform);
fn void shutdown() => api.shutdown();

<*
 A false begin is the backend saying skip this frame (a minimized window, a swapchain not ready).

 @param [&in] platform
*>
fn void draw(Millis dt, PlatformState* platform)
{
	if (!api.begin_frame(platform)) return;
	api.draw_frame(dt);
	api.end_frame();
}
