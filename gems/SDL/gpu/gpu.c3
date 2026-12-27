<*
 SDL_GPU render backend: one cleared render pass a frame, on the window the
 platform opened.
*>
module sdl_gpu;
import magic, sdl3;

$featdef MAGIC_GPU_DEBUG;

const uint SHADER_FORMATS = sdl3::GPU_SHADERFORMAT_SPIRV | sdl3::GPU_SHADERFORMAT_DXIL | sdl3::GPU_SHADERFORMAT_MSL;

const FColor CLEAR_COLOR = { 0.05, 0.05, 0.08, 1.0 };

<* What this gem keeps for the renderer it implements: `renderer.backend`. *>
struct Gpu
{
    GpuDevice device;
    sdl3::Window window;
    // The frame in flight: both null between frames, both live between a true begin and its end.
    GpuCommandBuffer commands;
    GpuTexture swapchain;
}

<* @param [&inout] owner *>
fn void on_load(App* owner, void** state)
{
    owner.renderer.backend = alloc::new(owner.memory.allocator(RENDERING), Gpu);
    if (!sdl3::init_sub_system(sdl3::INIT_VIDEO))
    {
        owner.log.error("SDL video did not come up, so SDL_gpu has nothing to draw on: %s", sdl3::get_error());
    }
}

<* @param [&inout] owner *>
fn void on_unload(App* owner, void** state)
{
    shutdown(&owner.renderer);
    sdl3::quit_sub_system(sdl3::INIT_VIDEO);
    alloc::free(owner.memory.allocator(RENDERING), owner.renderer.backend);
    owner.renderer.backend = null;
}

fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(desc, abi, "SDL_gpu", "1.0", "SDL_GPU render backend", "Jeremy Hummel",
        requires: { "SDL_base" },
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        implements: gems::@implements((graphics::Api){
            .init = &init,
            .shutdown = &shutdown,
            .begin_frame = &begin_frame,
            .draw_frame = &draw_frame,
            .end_frame = &end_frame,
        }),
        // The GPU device and its window claim live in SDL, out of the engine's reach.
        reload: WARM);
}

<*
 @param [&inout] renderer
 @param [&in] platform
*>
fn bool init(Renderer* renderer, graphics::Backend backend, platform::State* platform)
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
    sdl3::Window target = (sdl3::Window)platform.native_window;
    if (!target)
    {
        renderer.log.error("SDL_gpu has no window to draw to: the platform state carries none.");
        return false;
    }

    gpu.device = sdl3::create_gpu_device(SHADER_FORMATS, $feat(MAGIC_GPU_DEBUG), driver);
    if (!gpu.device)
    {
        renderer.log.error("SDL_gpu could not create a device for '%s': %s",
            driver ?: (ZString)"the default driver", sdl3::get_error());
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
fn void shutdown(Renderer* renderer)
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
 @param [&in] platform
*>
fn bool begin_frame(Renderer* renderer, platform::State* platform)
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
        abandon_frame(gpu);
        return false;
    }
    // No texture and no error is the driver saying not this frame (minimized, say).
    if (!gpu.swapchain)
    {
        abandon_frame(gpu);
        return false;
    }
    return true;
}

<*
 Clears the swapchain texture. Nothing to draw on unless begin_frame answered true.

 @param [&inout] renderer
*>
fn void draw_frame(Renderer* renderer, Millis dt)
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
 Submits the frame begin_frame started, if it started one.

 @param [&inout] renderer
*>
fn void end_frame(Renderer* renderer)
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

module sdl_gpu @private;
import magic, sdl3;

<* SDL's name for the backend's driver: null lets SDL choose. *>
fn ZString? driver_name(graphics::Backend backend)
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

<* @param [&inout] gpu *>
fn void abandon_frame(Gpu* gpu)
{
    if (gpu.commands) sdl3::cancel_gpu_command_buffer(gpu.commands);
    gpu.commands = {};
    gpu.swapchain = {};
}
