<* A gem that implements the renderer `Api` with SDL_GPU: one cleared render pass each frame. *>
module sdl_gpu;
import magic, sdl3;

$featdef MAGIC_GPU_DEBUG;

const uint SHADER_FORMATS @private = sdl3::GPU_SHADERFORMAT_SPIRV | sdl3::GPU_SHADERFORMAT_DXIL
    | sdl3::GPU_SHADERFORMAT_MSL;

const FColor CLEAR_COLOR @private = { 0.05, 0.05, 0.08, 1.0 };

<* The data of this gem, which `renderer.backend` points at. *>
struct Gpu @private
{
    GpuDevice device;
    sdl3::Window window;
    // The frame: the two fields are set from a begin that returns true to its end.
    GpuCommandBuffer commands;
    GpuTexture swapchain;
}

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "SDL_gpu",
        "1.0",
        "SDL_GPU render backend",
        "Jeremy Hummel",
        requires: { "SDL_base" },
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        implements: gems::@implements(
            (graphics::Api){
                .init = &init,
                .shutdown = &shutdown,
                .begin_frame = &begin_frame,
                .draw_frame = &draw_frame,
                .end_frame = &end_frame,
            }
        ),
        // The GPU device is in SDL, where the engine cannot keep it across a hot reload.
        reload: WARM
    );
}

module sdl_gpu @private;
import magic, sdl3;

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_load(app::Application* owner, void** state)
{
    owner.renderer.backend = alloc::new(owner.memory.allocator(RENDERING), Gpu);
    if (!sdl3::init_sub_system(sdl3::INIT_VIDEO))
    {
        owner.log.error("SDL video did not come up, so SDL_gpu has nothing to draw on: %s", sdl3::get_error());
    }
}

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_unload(app::Application* owner, void** state)
{
    shutdown(&owner.renderer);
    sdl3::quit_sub_system(sdl3::INIT_VIDEO);
    alloc::free(owner.memory.allocator(RENDERING), owner.renderer.backend);
    owner.renderer.backend = null;
}

<*
 @param [&inout] renderer
 @param [&in] window
*>
fn bool init(graphics::Renderer* renderer, graphics::Backend backend, platform::Window* window)
{
    Gpu* gpu = renderer.backend;
    if (gpu.device)
    {
        renderer.log.warn("SDL gpu backend initialized twice; ignoring the second.");
        return true;
    }
    ZString? driver = driver_name(backend);
    if (catch driver)
    {
        renderer.log.error("SDL_gpu does not speak renderer backend %s.", backend);
        return false;
    }
    sdl3::Window target = (sdl3::Window)window.native;
    if (!target)
    {
        renderer.log.error("SDL_gpu has no window to draw to: the window has no handle.");
        return false;
    }

    gpu.device = sdl3::create_gpu_device(SHADER_FORMATS, $feat(MAGIC_GPU_DEBUG), driver);
    if (!gpu.device)
    {
        renderer.log.error(
            "SDL_gpu could not create a device for '%s': %s",
            driver ?: (ZString)"the default driver",
            sdl3::get_error()
        );
        return false;
    }
    if (!sdl3::claim_window_for_gpu_device(gpu.device, target))
    {
        renderer.log.error("SDL_gpu could not claim the window: %s", sdl3::get_error());
        sdl3::destroy_gpu_device(gpu.device);
        gpu.device = {};
        return false;
    }
    gpu.window = target;
    renderer.log.info("SDL_gpu is up on '%s'.", sdl3::get_gpu_device_driver(gpu.device));
    return true;
}

<* @param [&inout] renderer *>
fn void shutdown(graphics::Renderer* renderer)
{
    Gpu* gpu = renderer.backend;
    if (!gpu.device) return;
    if (gpu.window) sdl3::release_window_from_gpu_device(gpu.device, gpu.window);
    gpu.window = {};
    sdl3::destroy_gpu_device(gpu.device);
    gpu.device = {};
}

<*
 @param [&inout] renderer
 @param [&in] window
*>
fn bool begin_frame(graphics::Renderer* renderer, platform::Window* window)
{
    Gpu* gpu = renderer.backend;
    if (!gpu.device || !gpu.window) return false;
    gpu.commands = sdl3::acquire_gpu_command_buffer(gpu.device);
    if (!gpu.commands)
    {
        renderer.log.error("SDL_gpu could not acquire a command buffer: %s", sdl3::get_error());
        return false;
    }
    uint width, height;
    if (!sdl3::wait_and_acquire_gpu_swapchain_texture(gpu.commands, gpu.window, &gpu.swapchain, &width, &height))
    {
        renderer.log.error("SDL_gpu could not acquire a swapchain texture: %s", sdl3::get_error());
        gpu.abandon_frame();
        return false;
    }
    // No texture and no error: the driver skips this frame, such as when the window is minimized.
    if (!gpu.swapchain)
    {
        gpu.abandon_frame();
        return false;
    }
    return true;
}

<*
 Clears the swapchain texture, if `begin_frame` returned true.

 @param [&inout] renderer
*>
fn void draw_frame(graphics::Renderer* renderer, chrono::Millis dt)
{
    Gpu* gpu = renderer.backend;
    if (!gpu.commands || !gpu.swapchain) return;
    GpuColorTargetInfo target = {
        .texture = gpu.swapchain,
        .clear_color = CLEAR_COLOR,
        .load_op = CLEAR,
        .store_op = STORE,
    };
    GpuRenderPass pass = sdl3::begin_gpu_render_pass(gpu.commands, &target, 1, null);
    if (!pass)
    {
        renderer.log.error("SDL_gpu could not begin a render pass: %s", sdl3::get_error());
        return;
    }
    sdl3::end_gpu_render_pass(pass);
}

<*
 Submits the frame that `begin_frame` started, if there is one.

 @param [&inout] renderer
*>
fn void end_frame(graphics::Renderer* renderer)
{
    Gpu* gpu = renderer.backend;
    if (!gpu.commands) return;
    if (!sdl3::submit_gpu_command_buffer(gpu.commands))
    {
        renderer.log.error("SDL_gpu could not submit the frame: %s", sdl3::get_error());
    }
    gpu.commands = {};
    gpu.swapchain = {};
}

<* Gives the SDL name of the driver of `backend`, or null to let SDL select the driver. *>
fn ZString? driver_name(graphics::Backend backend)
{
    switch (backend)
    {
        case NONE:   return null;
        case VULKAN: return "vulkan";
        case D3D12:  return "direct3d12";
        case METAL:  return "metal";
        default:     return NOT_FOUND~;
    }
}

<* @param [&inout] self *>
fn void Gpu.abandon_frame(&self)
{
    if (self.commands) sdl3::cancel_gpu_command_buffer(self.commands);
    self.commands = {};
    self.swapchain = {};
}
