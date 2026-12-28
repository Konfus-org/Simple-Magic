<* A command: a name, and the function that runs for it. *>
module magic::commands;
import magic;

<*
 @param [in] context : "the context of the command"
 @param [&inout] app
 @param [in] args : "the arguments of this run, which the hook must copy to keep"
*>
alias Hook = fn void(void* context, Application* app, String[] args);

<* A command that runs by its name: from the command line when it is registered, and at each later time. *>
struct Command
{
    String name;       // With no dashes, such as `fps` for the option `--fps`.
    String short_name; // A second name, such as `f` for `-f`. Empty for none.
    String help;       // One line that says what the command does and what arguments it takes.
    Hook run;          // It can get more than one call, and a call while the app runs.
    void* context;     // Not owned.
}

<*
 Says if `name` is the name or the short name of the command.

 @param [&in] self
*>
fn bool Command.is_named(&self, String name) => name.len > 0 && (name == self.name || name == self.short_name);
