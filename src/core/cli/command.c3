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
    cli::Hook action; // It can get more than one call, and a call while the app runs. Null after `bind`.
    cli::AnyBoundHook bound_action; // `bind` sets it.
    void* owner; // Of `bound_action`. Not owned.
}

<*
 @param [&inout] app
 @param [in] args : "the arguments of this run, which the hook must copy to keep"
*>
alias Hook = fn void(app::Application* app, String[] args);

<*
 @param [&inout] owner : "the value that the command was bound to"
 @param [&inout] app
 @param [in] args : "the arguments of this run, which the hook must copy to keep"
*>
alias BoundHook <Owner> = fn void(Owner* owner, app::Application* app, String[] args);

<*
 A `BoundHook` with no type, because one list holds the commands of all the owners.

 @param [&inout] owner
 @param [&inout] app
 @param [in] args
*>
alias AnyBoundHook = fn void(void* owner, app::Application* app, String[] args);

// --- Public API ---

<*
 Gives the command an action that also gets `owner`:

     const cli::Command SPAWN = { .name = "spawn", .desc = "Add a wolf" };

     fn void Game.spawn(&self, app::Application* app, String[] args) { ... }

     app.commands.registry.register(SPAWN.bind(self, &Game.spawn), &app.log);

 @param owner : "must stay in memory as long as the command"
 @param action : "a `cli::BoundHook` for the type of `owner`"
*>
macro cli::Command Command.bind(self, owner, action)
{
    cli::BoundHook{$Typeof(*owner)} typed = action;
    self.action = null;
    self.bound_action = (cli::AnyBoundHook)typed;
    self.owner = owner;
    return self;
}

<* @param [&in] self *>
fn bool Command.has_action(&self) => self.action || self.bound_action;

<*
 Says if `name` is the name or the short name of the command.

 @param [&in] self
*>
fn bool Command.is_named(&self, String name) => name.len > 0 && (name == self.name || name == self.short_name);

<*
 @param [&in] self
 @param [&in] other
*>
fn bool Command.has_same_action(&self, cli::Command* other)
{
    return self.action == other.action && self.bound_action == other.bound_action && self.owner == other.owner;
}

// --- Private API ---

module magic::cli @private;
import magic;

<*
 @param [&in] self
 @param [&inout] app
 @param [in] args
*>
fn void Command.run(&self, app::Application* app, String[] args)
{
    if (self.bound_action)
    {
        self.bound_action(self.owner, app, args);
        return;
    }
    self.action(app, args);
}
