<*
 The option `--bake`: the app bakes its assets and exits. A release does not have it, because its gems cannot bake.

     ./cubes --bake                   # Fill the cache, and find each mistake.
     ./cubes --bake release/Assets    # Put the baked files also in a copy of the folder of the assets.

 The app opens as `on_init` leaves it, so that it also bakes the asset types of the program. No asset loads, and there
 is no window. The exit code is 1 if an asset has a mistake.
*>
module magic::cli::bake_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "bake",
    .description = "Bake the assets and exit: --bake [a copy of the asset folder, which gets the baked files]",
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
    app.bake = { .is_due = true, .output = args.len ? app.commands.keep(args[0]) : "" };
}
