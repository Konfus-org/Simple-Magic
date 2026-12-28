<* The option `--help`: a list of each command. *>
module magic::cli::help_cmd;
import magic;

// --- Constants and faults ---

const cli::Command COMMAND = {
    .name = "help",
    .short_name = "h",
    .desc = "Get info on available options",
    .action = &run,
};

// --- Methods and internal helpers ---

module magic::cli::help_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    if (app.state == UNINITIALIZED)
    {
        app.commands.queue.push(COMMAND.name, {}); // The gems register their commands later, and the list needs them.
        return;
    }

    foreach (command : app.commands.registry.commands)
    {
        if (command.short_name.len)
        {
            app.log.info("%s, %s, %s", command.short_name, command.name, command.desc);
            continue;
        }
        app.log.info("%s, %s", command.name, command.desc);
    }
}
