<*
 The option `--bake`: the app bakes its assets and exits. A release does not have it, because its gems cannot bake.

     ./cubes --dirs . Gems build/Assets --bake build/cache 12

 The app opens as `on_init` leaves it, so that it also bakes the asset types of the program. No asset loads, and there
 is no window. The exit code is 1 if an asset has a mistake.
*>
module magic::cli::bake_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "bake",
    .description = "Bake the assets in their place and exit: --bake [cache folder] [version of the gems] [list]",
    .action = &run,
};

// --- Private API ---

module magic::cli::bake_cmd @private;
import magic;

<*
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(app::Application* app, String[] args)
{
    if (app.state != UNINITIALIZED)
    {
        app.log.warn("--bake is only for the start of an app.");
        return;
    }
    app.headless = true;
    app.bake = {
        .is_due = true,
        .cache = args.len > 0 ? app.commands.keep(args[0]) : "",
        .version = args.len > 1 ? app.commands.keep(args[1]) : "",
        .list = args.len > 2 ? app.commands.keep(args[2]) : "",
    };
}
