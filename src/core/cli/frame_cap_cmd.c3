<* The option `--frame-cap`: the largest number of frames in one second. *>
module magic::cli::frame_cap_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "frame-cap",
    .desc = "Hold the loop to a frame rate: --frame-cap <frames per second>",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::frame_cap_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    uint? cap = args.len ? args[0].to_uint() : NOT_FOUND~;
    if (catch cap)
    {
        app.log.warn("--frame-cap needs a number of frames per second");
        return;
    }
    app.frame_cap = cap;
}
