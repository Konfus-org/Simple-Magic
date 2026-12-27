<*
 SDL_GPU render backend: one cleared render pass a frame, on the window the
 platform opened.
*>
module sdl_gpu;
import magic, sdl3;

$featdef MAGIC_GPU_DEBUG;

const uint SHADER_FORMATS = sdl3::GPU_SHADERFORMAT_SPIRV | sdl3::GPU_SHADERFORMAT_DXIL | sdl3::GPU_SHADERFORMAT_MSL;
const FColor CLEAR_COLOR = { 0.05, 0.05, 0.08, 1.0 };

GpuDevice device @private;
sdl3::Window window @private;
// The frame in flight: both null between frames, both live between a true begin and its end.
GpuCommandBuffer commands @private;
GpuTexture swapchain @private;

<* @param [&in] owner *>
fn void on_load(App* owner)
{
	if (!sdl3::init_sub_system(sdl3::INIT_VIDEO))
	{
		log::error("SDL video did not come up, so SDL_gpu has nothing to draw on: %s", sdl3::get_error());
	}
}

<* @param [&in] owner *>
fn void on_unload(App* owner)
{
	shutdown();
	sdl3::quit_sub_system(sdl3::INIT_VIDEO);
}

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "SDL_gpu", "1.0", "SDL_GPU render backend", "Jeremy Hummel",
		requires: { "SDL_base" },
		hooks: { .on_load = &on_load, .on_unload = &on_unload },
		implements: gems::@implements((graphics::Api){
			.init = &init,
			.shutdown = &shutdown,
			.begin_frame = &begin_frame,
			.draw_frame = &draw_frame,
			.end_frame = &end_frame,
		}),
		// The GPU device and its window claim live in this library.
		reload: WARM);
	return &desc;
}

<* SDL's name for the backend's driver: null lets SDL choose. *>
fn ZString? driver_name(graphics::Backend backend) @private
{
	switch (backend)
	{
		case NONE: return null;
		case VULKAN: return "vulkan";
		case D3D12: return "direct3d12";
		case METAL: return "metal";
		default: return NOT_FOUND~;
	}
}

<* @param [&in] platform *>
fn bool init(graphics::Backend backend, platform::State* platform)
{
	if (device)
	{
		log::warn("SDL gpu backend initialized twice; ignoring the second.");
		return true;
	}
	ZString? driver = driver_name(backend);
	if (catch driver)
	{
		log::error("SDL_gpu does not speak renderer backend %s.", backend);
		return false;
	}
	sdl3::Window target = (sdl3::Window)platform.native_window;
	if (!target)
	{
		log::error("SDL_gpu has no window to draw to: the platform state carries none.");
		return false;
	}

	device = sdl3::create_gpu_device(SHADER_FORMATS, $feat(MAGIC_GPU_DEBUG), driver);
	if (!device)
	{
		log::error("SDL_gpu could not create a device for '%s': %s", driver ?: (ZString)"the default driver", sdl3::get_error());
		return false;
	}
	if (!sdl3::claim_window_for_gpu_device(device, target))
	{
		log::error("SDL_gpu could not claim the window: %s", sdl3::get_error());
		sdl3::destroy_gpu_device(device);
		device = {};
		return false;
	}
	window = target;
	log::info("SDL_gpu is up on '%s'.", sdl3::get_gpu_device_driver(device));
	return true;
}

fn void shutdown()
{
	if (!device) return;
	if (window) sdl3::release_window_from_gpu_device(device, window);
	window = {};
	sdl3::destroy_gpu_device(device);
	device = {};
}

<* @param [&in] platform *>
fn bool begin_frame(platform::State* platform)
{
	if (!device || !window) return false;
	commands = sdl3::acquire_gpu_command_buffer(device);
	if (!commands)
	{
		log::error("SDL_gpu could not acquire a command buffer: %s", sdl3::get_error());
		return false;
	}
	uint width, height;
	if (!sdl3::wait_and_acquire_gpu_swapchain_texture(commands, window, &swapchain, &width, &height))
	{
		log::error("SDL_gpu could not acquire a swapchain texture: %s", sdl3::get_error());
		abandon_frame();
		return false;
	}
	// No texture and no error is the driver saying not this frame (minimized, say).
	if (!swapchain)
	{
		abandon_frame();
		return false;
	}
	return true;
}

<* Clears the swapchain texture. Nothing to draw on unless begin_frame answered true. *>
fn void draw_frame(Millis dt)
{
	if (!commands || !swapchain) return;
	GpuColorTargetInfo target = {
		.texture = swapchain,
		.clear_color = CLEAR_COLOR,
		.load_op = CLEAR,
		.store_op = STORE,
	};
	GpuRenderPass pass = sdl3::begin_gpu_render_pass(commands, &target, 1, null);
	if (!pass)
	{
		log::error("SDL_gpu could not begin a render pass: %s", sdl3::get_error());
		return;
	}
	sdl3::end_gpu_render_pass(pass);
}

<* Submits the frame begin_frame started, if it started one. *>
fn void end_frame()
{
	if (!commands) return;
	if (!sdl3::submit_gpu_command_buffer(commands)) log::error("SDL_gpu could not submit the frame: %s", sdl3::get_error());
	commands = {};
	swapchain = {};
}

fn void abandon_frame() @private
{
	if (commands) sdl3::cancel_gpu_command_buffer(commands);
	commands = {};
	swapchain = {};
}
