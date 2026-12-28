<* The option `--name`: the name of the app. *>
module magic::cli::name_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "name",
    .short_name = "n",
    .desc = "Define name of application: --name <name>",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::name_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    if (args.len < 1)
    {
        app.log.warn("--name needs a value");
        return;
    }
    app.name = app.commands.keep(args[0]);
    if (app.state != RUNNING) return; // The window is not open yet, and it opens with this name.
    app.window.title = app.name;
    app.window.apply();
}
