<* The option `--headless`: an app with no window and no renderer. *>
module magic::cli::headless_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "headless",
    .description = "Run with no window and no renderer",
    .action = &run,
};

// --- Private API ---

module magic::cli::headless_cmd @private;
import magic;

<*
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(app::Application* app, String[] args)
{
    app.headless = true;
    if (app.state == RUNNING) app.close_window();
}
