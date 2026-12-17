<*
 The renderer: a render backend gem fills `Api`; the app's `Renderer`
 drives a begin / draw / end frame through it.
*>
module magic::graphics;
import magic;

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
