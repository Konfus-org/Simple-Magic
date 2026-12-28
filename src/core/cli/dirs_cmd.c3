<* The option `--dirs`: the folders of the app. *>
module magic::cli::dirs_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "dirs",
    .short_name = "d",
    .desc = "Define directories: --dirs <root> <gems> <assets>",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::dirs_cmd @private;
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
        app.log.warn("--dirs needs 3 values");
        return;
    }
    app.dirs = { app.commands.keep(args[0]), app.commands.keep(args[1]), app.commands.keep(args[2]) };
}
