<* The option `--dirs`: the folders of the app. *>
module magic::cli::dirs_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "dirs",
    .short_name = "d",
    .description = "Define directories: --dirs <root> <gems> <assets>",
    .action = &run,
};

// --- Private API ---

module magic::cli::dirs_cmd @private;
import magic;

<*
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(app::Application* app, String[] args)
{
    if (args.len < 3)
    {
        app.log.warn("--dirs needs 3 values");
        return;
    }
    // The cache folder stays the one of the program.
    app.dirs.root = app.commands.keep(args[0]);
    app.dirs.gem_folder = app.commands.keep(args[1]);
    app.dirs.asset_folder = app.commands.keep(args[2]);
}
