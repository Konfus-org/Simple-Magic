<* The commands that the app and its gems registered, by name. *>
module magic::cli;
import std::collections::list, magic;

// --- Types ---

<* Each command that can run by its name. *>
struct Registry
{
    List{cli::Command} commands;
}

// --- Methods and internal helpers ---

<* @param [&inout] self *>
fn void Registry.init(&self, Allocator allocator) => self.commands.init(allocator, 0);

<* @param [&inout] self *>
fn void Registry.free(&self) => self.commands.free();

<*
 Registers `command`, and refuses it with a warning if a registered command has one of its names.

 @param [&inout] self
 @param [&in] log : "gets the warning"
 @return "true if the command is registered"
 @require command.name.len > 0 : "a command has a name"
 @require command.action != null
*>
fn bool Registry.register(&self, cli::Command command, debug::Log* log)
{
    foreach (&other : self.commands)
    {
        if (!other.is_named(command.name) && !other.is_named(command.short_name))
        {
            continue;
        }
        log.warn("Command '%s' is not registered: the command '%s' has one of its names.", command.name, other.name);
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
fn cli::Command*? Registry.try_find(&self, String name)
{
    foreach (&command : self.commands)
    {
        if (command.is_named(name)) return command;
    }
    return NOT_FOUND~;
}
