<* The option `--headless`: an app with no window and no renderer. *>
module magic::cli::headless_cmd;
import magic;

const cli::Command COMMAND = {
    .name = "headless",
    .desc = "Run with no window and no renderer",
    .action = &run,
};

module magic::cli::headless_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    app.headless = true;
    if (app.state != RUNNING) return;
    app.renderer.api.shutdown(&app.renderer);
    app.window.close();
}
