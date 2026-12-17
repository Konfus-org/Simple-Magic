<*
 The renderer: a render backend gem fills `Api`; the app's `Renderer`
 drives a begin / draw / end frame through it.
*>
module magic::render;
import magic, magic::platform;

enum Backend : char
{
	NONE,
	OPENGL,
	VULKAN,
	D3D11,
	D3D12,
	METAL,
}

<* @param [&in] platform *>
alias InitFn = fn bool(Backend backend, platform::State* platform);
alias ShutdownFn = fn void();
<* @param [&in] platform *>
alias BeginFrameFn = fn bool(platform::State* platform);
alias DrawFrameFn = fn void(Millis dt);
alias EndFrameFn = fn void();

struct Api
{
	InitFn init;
	ShutdownFn shutdown;
	BeginFrameFn begin_frame;
	DrawFrameFn draw_frame;
	EndFrameFn end_frame;
}

const Api DEFAULTS = {
	.init = fn (backend, platform) => false,
	.shutdown = fn () {},
	.begin_frame = fn (platform) => false,
	.draw_frame = fn (dt) {},
	.end_frame = fn () {},
};

<* The render slot table: what the app draws its frames through. *>
struct Renderer
{
	Api api;
}

<*
 @param [&in] self
 @param [&in] platform
*>
fn bool Renderer.init(&self, Backend backend, platform::State* platform) => self.api.init(backend, platform);

<* @param [&in] self *>
fn void Renderer.shutdown(&self) => self.api.shutdown();

<*
 A false begin is the backend saying skip this frame (a minimized window, a
 swapchain not ready).

 @param [&in] self
 @param [&in] platform
*>
fn void Renderer.draw(&self, Millis dt, platform::State* platform)
{
	if (!self.api.begin_frame(platform)) return;
	self.api.draw_frame(dt);
	self.api.end_frame();
}
