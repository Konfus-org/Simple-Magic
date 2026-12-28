<* The option `--window`: the size and the mode of the window. *>
module magic::cli::window_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "window",
    .short_name = "w",
    .desc = "Define window properties: --window <width> <height> <windowed|fullscreen>",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::window_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    if (args.len < 3)
    {
        app.log.warn("--window needs 3 values");
        return;
    }

    uint? width = args[0].to_uint();
    uint? height = args[1].to_uint();
    if (catch width, height)
    {
        app.log.warn("--window: '%s' x '%s' is not a window size", args[0], args[1]);
        return;
    }

    platform::WindowMode? mode = utils::@named(platform::WindowMode, args[2]);
    if (catch mode)
    {
        app.log.warn("--window: '%s' is not a window mode (windowed or fullscreen)", args[2]);
        return;
    }

    app.window.size = { width, height };
    app.window.mode = mode;
    if (app.state == RUNNING) app.window.apply();
}
