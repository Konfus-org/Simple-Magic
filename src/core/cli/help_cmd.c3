<* The option `--help`: a list of each command. *>
module magic::cli::help_cmd;
import magic;

const commands::Command COMMAND = {
    .name = "help",
    .short_name = "h",
    .help = "Get info on available options",
    .run = &run,
};

module magic::cli::help_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    foreach (command : app.commands.registry.commands)
    {
        if (command.short_name.len)
        {
            app.log.info("%s, %s, %s", command.short_name, command.name, command.help);
            continue;
        }
        app.log.info("%s, %s", command.name, command.help);
    }
}
