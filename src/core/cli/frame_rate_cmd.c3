<* The command `fps`: the frame rate at the time of the run. *>
module magic::cli::frame_rate_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "fps",
    .short_name = "f",
    .desc = "Log the frame rate, from the second frame on",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::frame_rate_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    double rate = app.frame.rate();
    if (rate == 0)
    {
        app.log.warn("There is no frame rate before the second frame.");
        return;
    }
    app.log.info("FPS: %.1f", rate);
}
