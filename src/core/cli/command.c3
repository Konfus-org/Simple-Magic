<* A command: a name, and the function that runs for it. *>
module magic::cli;
import magic;

// --- Types ---

<* A command that runs by its name: from an option of the command line, and from each later request. *>
struct Command
{
    String name; // With no dashes, such as `fps` for the option `--fps`.
    String short_name; // A second name, such as `f` for `-f`. Empty for none.
    String desc; // One line that says what the command does and what arguments it takes.
    cli::Hook action; // It can get more than one call, and a call while the app runs.
    void* context; // Not owned.
}

<*
 @param [in] context : "the context of the command"
 @param [&inout] app
 @param [in] args : "the arguments of this run, which the hook must copy to keep"
*>
alias Hook = fn void(void* context, app::Application* app, String[] args);

// --- Methods and internal helpers ---

<*
 Says if `name` is the name or the short name of the command.

 @param [&in] self
*>
fn bool Command.is_named(&self, String name) => name.len > 0 && (name == self.name || name == self.short_name);
