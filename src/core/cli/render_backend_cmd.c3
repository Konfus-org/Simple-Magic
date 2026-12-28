<* The option `--render-backend`: the backend that the renderer must use. *>
module magic::cli::render_backend_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "render-backend",
    .desc = "Choose what the renderer draws with: --render-backend <vulkan|d3d12|metal|...>",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::render_backend_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    graphics::Backend? backend = args.len ? utils::@named(graphics::Backend, args[0]) : NOT_FOUND~;
    if (catch backend)
    {
        app.log.warn("--render-backend needs a render backend (vulkan, d3d12, metal, ...)");
        return;
    }
    app.render_backend = backend;
}
