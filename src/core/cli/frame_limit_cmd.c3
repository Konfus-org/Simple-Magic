<* The option `--frames`: the number of frames that the app runs. *>
module magic::cli::frame_limit_cmd;
import magic;

const commands::Command COMMAND = {
    .name = "frames",
    .help = "Exit after a number of frames: --frames <count>",
    .is_startup = true,
    .run = &run,
};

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
