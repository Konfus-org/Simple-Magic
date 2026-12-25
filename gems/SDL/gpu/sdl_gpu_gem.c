/**
 * @file sdl_gpu_gem.c
 * @author Jeremy Hummel (konfusdev@gmail.com)
 * @brief The SDL render backend's identity: lifecycle hooks and the one table
 * binding the render slots the gem fills, top to bottom in this one file: the
 * device, the frame cycle, lifecycle, registration. The window this draws to
 * is not this gem's to open: it arrives in the platform state's data box.
 *
 * Requires SDL_base, which brings SDL up and wires it into the engine's
 * memory and log. Video is asked for here and not left to SDL_platform: a
 * window is what SDL_GPU claims onto, so this gem needs the subsystem whether
 * or not another gem happens to have opened it. SDL refcounts it, so both
 * asking is two matched pairs rather than a conflict.
 * @version 1.0
 * @date 2026-09-11
 * @copyright MagicGameEngine is Copyright (c) Jeremy Hummel
 */

#include "magic/debug/asserts.h"
#include "magic/debug/logging.h"
#include "magic/gems/slots.h"
#include "magic/gems/state.h"
#include "magic/memory/box.h"
#include "magic/rendering/slots.h"
#include <SDL3/SDL.h>

/* ========================================================================== */
/* The device: SDL_GPU brought up against the window the platform opened, and */
/* put back down. Once per run.                                               */
/* ========================================================================== */

/**
 * @brief Every shader form this gem will take. SDL picks the one the driver
 * it chose actually speaks, so asking for all three is asking for whichever
 * fits rather than for three separate things.
 */
#define SDL_GPU_SHADER_FORMATS                                                                     \
    (SDL_GPU_SHADERFORMAT_SPIRV | SDL_GPU_SHADERFORMAT_DXIL | SDL_GPU_SHADERFORMAT_MSL)

/** @brief The device this gem records through; NULL until init succeeds. */
static SDL_GPUDevice* g_device = NULL;

/** @brief The window claimed for that device. Borrowed from the platform gem. */
static SDL_Window* g_window = NULL;

/**
 * @brief The SDL driver name an engine backend asks for.
 * @param backend The backend the engine wants.
 * @param out_name Receives the driver name, or NULL for SDL's own pick.
 * @return FALSE for a backend SDL_GPU does not speak, which is this gem
 * saying no rather than quietly drawing through something else.
 */
static b8 sdl_gpu_driver_name(const mg_renderer_api backend, const char** out_name) {
    *out_name = NULL;
    switch (backend) {
        case MG_RENDERER_BACKEND_NONE:
            // Nothing named, so whatever SDL finds best on this machine.
            return TRUE;
        case MG_RENDERER_BACKEND_VULKAN:
            *out_name = "vulkan";
            return TRUE;
        case MG_RENDERER_BACKEND_D3D12:
            *out_name = "direct3d12";
            return TRUE;
        case MG_RENDERER_BACKEND_METAL:
            *out_name = "metal";
            return TRUE;
        case MG_RENDERER_BACKEND_OPENGL:
        case MG_RENDERER_BACKEND_D3D11:
        default:
            return FALSE;
    }
}

/**
 * @brief The window the platform gem put in the state's data box.
 * Boxed by address, so the box carries the handle: one dereference, and a
 * size check first, because the box is untyped and a platform gem that is not
 * an SDL one will have put something else entirely in it.
 * @param platform_state The state the engine handed the init.
 * @return The window, or NULL when the state carries none.
 */
static SDL_Window* sdl_window_from_platform(const mg_platform_state* platform_state) {
    if (platform_state == NULL || platform_state->data.data == NULL
        || platform_state->data.size != sizeof(SDL_Window*)) {
        return NULL;
    }
    return *mg_unbox(SDL_Window*, platform_state->data);
}

/** @brief gs_render_backend_init via SDL_GPU: the device, and the window claimed. */
static b8 sdl_init_render_backend(
    const mg_renderer_api backend,
    const mg_platform_state* platform_state) {
    if (g_device != NULL) {
        MG_WARN("SDL gpu backend initialized twice; ignoring the second.");
        return TRUE;
    }

    const char* driver = NULL;
    if (!sdl_gpu_driver_name(backend, &driver)) {
        MG_ERROR("SDL_gpu does not speak renderer backend %d.", (int)backend);
        return FALSE;
    }

    SDL_Window* window = sdl_window_from_platform(platform_state);
    if (window == NULL) {
        MG_ERROR("SDL_gpu has no window to draw to: the platform state carries none.");
        return FALSE;
    }

    /* DEBUG_MAGIC is the build flavour every gem is compiled with, so the
     * validation layers ride along exactly where the asserts and the logs
     * already do. */
#if defined(DEBUG_MAGIC)
    const bool debug_mode = true;
#else
    const bool debug_mode = false;
#endif

    g_device = SDL_CreateGPUDevice(SDL_GPU_SHADER_FORMATS, debug_mode, driver);
    if (g_device == NULL) {
        MG_ERROR(
            "SDL_gpu could not create a device for '%s': %s",
            driver != NULL ? driver : "the default driver",
            SDL_GetError());
        return FALSE;
    }

    if (!SDL_ClaimWindowForGPUDevice(g_device, window)) {
        MG_ERROR("SDL_gpu could not claim the window: %s", SDL_GetError());
        SDL_DestroyGPUDevice(g_device);
        g_device = NULL;
        return FALSE;
    }

    g_window = window;
    MG_INFO("SDL_gpu is up on '%s'.", SDL_GetGPUDeviceDriver(g_device));
    return TRUE;
}

/** @brief gs_render_backend_shutdown via SDL_GPU. Safe when never initialized. */
static void sdl_shutdown_render_backend(void) {
    if (g_device == NULL) {
        return;
    }

    /* Released before the device goes, and only if the window is still there:
     * the platform gem may have destroyed it already, and releasing a window
     * that is gone is a call into freed memory. Unload order keeps that from
     * happening -- SDL_gpu and SDL_platform are siblings, so neither waits on
     * the other -- which is why the window is checked rather than assumed. */
    if (g_window != NULL) {
        SDL_ReleaseWindowFromGPUDevice(g_device, g_window);
        g_window = NULL;
    }

    SDL_DestroyGPUDevice(g_device);
    g_device = NULL;
}

/* ========================================================================== */
/* The frame cycle: the command buffer and swapchain texture one frame is     */
/* recorded into, between a begin that answered TRUE and its end.             */
/* ========================================================================== */

/** @brief What a frame with nothing drawn into it clears to. */
#define SDL_GPU_CLEAR_COLOR                                                                        \
    (LITERAL(SDL_FColor) {.r = 0.05f, .g = 0.05f, .b = 0.08f, .a = 1.0f})

/* The frame in flight: both NULL between frames, both live between a TRUE
 * begin and its end. Nothing here outlives a frame, so there is nothing for
 * the shutdown to release. */
static SDL_GPUCommandBuffer* g_commands = NULL;
static SDL_GPUTexture* g_swapchain = NULL;

/** @brief Gives the command buffer back unrecorded, for a frame not worth opening. */
static void sdl_abandon_frame(void) {
    if (g_commands != NULL) {
        SDL_CancelGPUCommandBuffer(g_commands);
        g_commands = NULL;
    }
    g_swapchain = NULL;
}

/** @brief gs_render_backend_begin_frame via SDL_GPU. */
static b8 sdl_begin_frame(const mg_platform_state* platform_state) {
    /* The size the engine reports is the window's, and the swapchain's is the
     * driver's answer about the same window; the acquire below is the one
     * that decides, so the state is not read here. */
    MG_UNUSED(platform_state);

    if (g_device == NULL || g_window == NULL) {
        return FALSE;
    }

    g_commands = SDL_AcquireGPUCommandBuffer(g_device);
    if (g_commands == NULL) {
        MG_ERROR("SDL_gpu could not acquire a command buffer: %s", SDL_GetError());
        return FALSE;
    }

    /* Waits for the swapchain rather than taking whatever is ready, which is
     * what paces the engine to the display instead of to a spin. */
    u32 width = 0;
    u32 height = 0;
    if (!SDL_WaitAndAcquireGPUSwapchainTexture(g_commands, g_window, &g_swapchain, &width, &height)) {
        MG_ERROR("SDL_gpu could not acquire a swapchain texture: %s", SDL_GetError());
        sdl_abandon_frame();
        return FALSE;
    }

    /* No texture and no error is the driver saying not this frame -- a
     * minimized window, a swapchain being rebuilt. Not a failure, so nothing
     * is logged; the frame is simply skipped, and neither draw nor end runs. */
    if (g_swapchain == NULL) {
        sdl_abandon_frame();
        return FALSE;
    }

    return TRUE;
}

/** @brief gs_render_backend_draw_frame via SDL_GPU. */
static void sdl_draw_frame(const ts delta_time) {
    // Nothing animates yet: the pass below clears and draws nothing into it.
    MG_UNUSED(delta_time);

    MG_ASSERT_RETURN_IF(
        g_commands != NULL && g_swapchain != NULL,
        "a draw only follows a begin that answered TRUE");

    /* One pass that clears and stores. It is what makes the frame a frame
     * until there is geometry to put in it: without a pass the swapchain
     * texture is never written, and presenting an untouched one is undefined. */
    SDL_GPUColorTargetInfo target = {0};
    target.texture = g_swapchain;
    target.clear_color = SDL_GPU_CLEAR_COLOR;
    target.load_op = SDL_GPU_LOADOP_CLEAR;
    target.store_op = SDL_GPU_STOREOP_STORE;

    SDL_GPURenderPass* pass = SDL_BeginGPURenderPass(g_commands, &target, 1, NULL);
    if (pass == NULL) {
        MG_ERROR("SDL_gpu could not begin a render pass: %s", SDL_GetError());
        return;
    }
    SDL_EndGPURenderPass(pass);
}

/** @brief gs_render_backend_end_frame via SDL_GPU: submits and presents. */
static void sdl_end_frame(void) {
    MG_ASSERT_RETURN_IF(g_commands != NULL, "an end only follows a begin that answered TRUE");

    // The submit presents: the swapchain texture was acquired for this window.
    if (!SDL_SubmitGPUCommandBuffer(g_commands)) {
        MG_ERROR("SDL_gpu could not submit the frame: %s", SDL_GetError());
    }

    g_commands = NULL;
    g_swapchain = NULL;
}

/* ========================================================================== */
/* Lifecycle                                                                  */
/* ========================================================================== */

/**
 * @brief Prepares the gem when the engine loads it. The device waits for
 * gs_render_backend_init, which is where the engine says which backend it
 * wants and hands over the window; all this can do beforehand is make sure
 * there is a video subsystem for that window to have come from.
 * @param owner The app the gem was loaded into.
 */
static void sdl_gpu_on_load(mg_app* owner) {
    MG_UNUSED(owner);

    if (!SDL_InitSubSystem(SDL_INIT_VIDEO)) {
        MG_ERROR("SDL video did not come up, so SDL_gpu has nothing to draw on: %s", SDL_GetError());
    }
}

/**
 * @brief Tears the gem down when the engine unloads it.
 * @param owner The app the gem was loaded into.
 */
static void sdl_gpu_on_unload(mg_app* owner) {
    MG_UNUSED(owner);

    /* Called directly, not through the slot: by unload time the loader may
     * have already put the slot back to its default. An unload without a
     * shutdown still releases the device this way. */
    sdl_shutdown_render_backend();

    SDL_QuitSubSystem(SDL_INIT_VIDEO);
}

/* ========================================================================== */
/* Registration                                                               */
/* ========================================================================== */

MG_PROVIDE_GEM(
    "SDL_gpu",
    "1.0",
    "SDL_GPU render backend",
    "Jeremy Hummel",
    MG_GEM_REQUIRES("SDL_base"),
    sdl_gpu_on_load,
    NULL,
    NULL,
    sdl_gpu_on_unload)

MG_GEM_FILL_SLOTS(
    MG_GEM_FILL_SLOT(gs_render_backend_init, sdl_init_render_backend),
    MG_GEM_FILL_SLOT(gs_render_backend_shutdown, sdl_shutdown_render_backend),
    MG_GEM_FILL_SLOT(gs_render_backend_begin_frame, sdl_begin_frame),
    MG_GEM_FILL_SLOT(gs_render_backend_draw_frame, sdl_draw_frame),
    MG_GEM_FILL_SLOT(gs_render_backend_end_frame, sdl_end_frame))
