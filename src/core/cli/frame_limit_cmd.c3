<* The option `--frames`: the number of frames that the app runs. *>
module magic::cli::frame_limit_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "frames",
    .desc = "Exit after a number of frames: --frames <count>",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::frame_limit_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    ulong? count = args.len ? args[0].to_ulong() : NOT_FOUND~;
    if (catch count)
    {
        app.log.warn("--frames needs a number of frames");
        return;
    }
    app.frame_limit = count;
}
