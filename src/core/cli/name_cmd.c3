<* The option `--name`: the name of the app. *>
module magic::cli::name_cmd;
import magic;

const commands::Command COMMAND = {
    .name = "name",
    .short_name = "n",
    .help = "Define name of application: --name <name>",
    .is_startup = true,
    .run = &run,
};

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
    app.name = args[0];
    app.window.title = app.name;
}
