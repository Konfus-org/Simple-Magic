<* The commands of the engine, which each app has. *>
module magic::cli;
import magic;

<* A gem cannot register a command with one of their names. *>
const commands::Command[] COMMANDS = {
    help_cmd::COMMAND,
    name_cmd::COMMAND,
    window_cmd::COMMAND,
    dirs_cmd::COMMAND,
    frame_rate_cmd::COMMAND,
    frame_cap_cmd::COMMAND,
    render_backend_cmd::COMMAND,
    headless_cmd::COMMAND,
    frame_limit_cmd::COMMAND,
};

<*
 Gives the value of the enum `$Type` that has the name `name`, in upper case or lower case.

 @return? NOT_FOUND : "no value has that name"
*>
macro @named($Type, String name)
{
    foreach (i, value_name : $Type::names)
    {
        if (!name.compare_to_ignore_case(value_name)) return $Type::from_ordinal(i);
    }
    return NOT_FOUND~;
}
