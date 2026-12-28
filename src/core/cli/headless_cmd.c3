<* The option `--headless`: an app with no window and no renderer. *>
module magic::cli::headless_cmd;
import magic;

const commands::Command COMMAND = {
    .name = "headless",
    .help = "Run with no window and no renderer",
    .is_startup = true,
    .run = &run,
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
}
