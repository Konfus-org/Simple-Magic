<* The option `--dirs`: the folders of the app. *>
module magic::cli::dirs_cmd;
import magic;

const commands::Command COMMAND = {
    .name = "dirs",
    .short_name = "d",
    .help = "Define directories: --dirs <root> <gems> <assets>",
    .is_startup = true,
    .run = &run,
};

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
    app.dirs = { args[0], args[1], args[2] };
}
