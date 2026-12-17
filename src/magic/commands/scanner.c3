<* Reading commands off a command line. *>
module magic::commands @private;

<*
 Whether `name` (as typed, dashes stripped) names `code`: its whole name in
 lower case, or just its first letter.
*>
fn bool Code.is_named(self, String name)
{
	String long_name = Code::names[self.ordinal];
	if (name.len == 1) return name[0] == long_name[0].to_lower();
	if (name.len != long_name.len) return false;
	foreach (i, c : name)
	{
		if (c != long_name[i].to_lower()) return false;
	}
	return true;
}

<* The code `name` stands for, NONE if none. *>
fn Code match(String name)
{
	foreach (code : Code::values[1..])
	{
		if (code.is_named(name)) return code;
	}
	return NONE;
}

excuse NO_MORE_CMDS;

<* One command as typed: its name, dashes stripped, and the arguments after it. *>
struct Token
{
	String name;
	String[] args; // A view into argv.
}

<* Walks argv yielding each command and the arguments that follow it. *>
struct Scanner
{
	String[] argv;
	usz index;
}

fn bool is_cmd(String arg) => arg.len > 1 && arg[0] == '-';

<*
 @param [&inout] self
 @return? NO_MORE_CMDS : "at the end of argv, or at an argument that is not a command"
*>
fn Token? Scanner.next(&self)
{
	if (self.index >= self.argv.len || !is_cmd(self.argv[self.index])) return NO_MORE_CMDS~;
	String arg = self.argv[self.index++];
	usz first = self.index;
	while (self.index < self.argv.len && !is_cmd(self.argv[self.index])) self.index++;
	return {
		.name = arg[1] == '-' ? arg[2..] : arg[1..],
		.args = self.argv[first:self.index - first],
	};
}
