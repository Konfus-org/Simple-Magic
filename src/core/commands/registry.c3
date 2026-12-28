<* The commands that the app and its gems registered, which run by name. *>
module magic::commands;
import std::collections::list, magic;

<* Each command that can run by its name. *>
struct Registry
{
    List{commands::Command} commands;
    debug::Log* log; // Not owned.
}

<*
 @param [&inout] self
 @param [&in] log : "gets a warning for a registration that is refused"
*>
fn void Registry.init(&self, Allocator allocator, debug::Log* log)
{
    self.commands.init(allocator, 0);
    self.log = log;
}

<* @param [&inout] self *>
fn void Registry.free(&self) => self.commands.free();

<*
 Registers `command`, and refuses it with a warning if a registered command has one of its names.

 @param [&inout] self
 @return "true if the command is registered"
 @require command.name.len > 0 : "a command has a name"
 @require command.run != null
*>
fn bool Registry.register(&self, commands::Command command)
{
    foreach (&other : self.commands)
    {
        if (!other.is_named(command.name) && !other.is_named(command.short_name)) continue;
        self.log.warn(
            "Command '%s' is not registered: the command '%s' has one of its names.",
            command.name,
            other.name
        );
        return false;
    }
    self.commands.push(command);
    return true;
}

<*
 Removes the command with the name `name`.

 @param [&inout] self
*>
fn void Registry.unregister(&self, String name)
{
    foreach (i, command : self.commands)
    {
        if (command.name != name) continue;
        self.commands.remove_at(i);
        return;
    }
}

<*
 Gives the command that has `name` as its name or its short name.

 @param [&in] self
 @return? NOT_FOUND
*>
fn commands::Command*? Registry.find(&self, String name)
{
    foreach (&command : self.commands)
    {
        if (command.is_named(name)) return command;
    }
    return NOT_FOUND~;
}

<*
 Runs the command that has `name` as its name or its short name, at any time of the life of the app.

 @param [&in] self
 @param [&inout] app
 @param [in] args : "the arguments of this run"
 @return "true if a command ran"
*>
fn bool Registry.run(&self, app::Application* app, String name, String[] args)
{
    commands::Command*? command = self.find(name);
    if (catch command) return false;
    command.run(command.context, app, args);
    return true;
}

<*
 Removes each command whose hook is in `library`.

 @param [&inout] self
 @param [&inout] libraries
 @param [in] library : "a result of `Libraries.library_of`"
 @return "the number of commands that it removed"
*>
fn sz Registry.forget_library(&self, platform::Libraries* libraries, void* library)
{
    sz dropped = 0;
    foreach_r (i, command : self.commands)
    {
        if (!libraries.has_address(library, (void*)command.run)) continue;
        self.commands.remove_at(i);
        dropped++;
    }
    return dropped;
}
