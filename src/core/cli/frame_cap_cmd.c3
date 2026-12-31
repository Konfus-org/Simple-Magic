<* The option `--frame-cap`: the largest number of frames in one second. *>
module magic::cli::frame_cap_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "frame-cap",
    .description = "Hold the loop and the renderer to a frame rate: --frame-cap <frames per second>",
    .action = &run,
};

// --- Private API ---

module magic::cli::frame_cap_cmd @private;
import magic;

<*
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(app::Application* app, String[] args)
{
    uint? cap = args.len ? args[0].to_uint() : NOT_FOUND~;
    if (catch cap)
    {
        app.log.warn("--frame-cap needs a number of frames per second");
        return;
    }
    app.frame_cap = cap;
}
