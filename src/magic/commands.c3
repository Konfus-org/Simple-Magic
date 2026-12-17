<*
 Commands: things to do, from the command line or anywhere else.

 A command's name on the command line is its code's name in lower case, so
 adding a code to Code is all it takes for the parser to recognise
 `--that-name` (and its first letter, `-t`). The C engine kept a hand-written
 strcmp chain in step with the enum; reflection keeps them in step instead.
*>
module magic::commands;
import std::collections::list, magic::log, magic::memory, magic::image;

enum Code : uint
{
	NONE,
	HELP,
	NAME,
	DIRS,
	WINDOW,
}

struct Cmd
{
	Code code;
	String[] args;
}

<*
 Answer true to mark the command handled, which stops it travelling further.

 @param [&in] cmd
*>
alias Handler = fn bool(void* listener, Cmd* cmd);

struct Binding
{
	Code code;
	void* listener;
	Handler handler;
}

struct Registry
{
	List{Binding} bindings;
}

<* @param [&inout] self *>
fn void Registry.init(&self) => self.bindings.init(memory::allocator(APPLICATION), 0);

<* @param [&inout] self *>
fn void Registry.free(&self) => self.bindings.free();

<*
 @param [&inout] self
 @require [handler] handler != null : "handler must not be null"
*>
fn void Registry.bind(&self, Code code, void* listener, Handler handler)
{
	self.bindings.push({ code, listener, handler });
}

<* @param [&inout] self *>
fn void Registry.unbind(&self, Code code, void* listener, Handler handler)
{
	foreach (i, b : self.bindings)
	{
		if (b.code != code || b.listener != listener || b.handler != handler) continue;
		self.bindings.remove_at(i);
		return;
	}
}

<*
 @param [&in] self
 @return "true if a handler took the command"
*>
fn bool Registry.run(&self, Cmd cmd)
{
	foreach (b : self.bindings)
	{
		if (b.code == cmd.code && b.handler(b.listener, &cmd)) return true;
	}
	return false;
}

<*
 Runs every command on the command line, warning about any it does not know.
 argv[0], the program, is skipped; each command takes the arguments up to the
 next one, and the first argument that is not a command ends the scan.

 @param [&in] self
 @param [in] argv
*>
fn void Registry.run_cmd_line(&self, String[] argv)
{
	Scanner scanner = { .argv = argv, .index = 1 };
	while (try token = scanner.next())
	{
		Code code = match(token.name);
		if (code == NONE)
		{
			log::warn("unknown option: %s", token.name);
			continue;
		}
		self.run({ code, token.args });
	}
}

<*
 Drop every binding whose handler lies in the image based at `base`.

 @param [&inout] self
 @return "how many were dropped"
*>
fn sz Registry.forget_image(&self, void* base)
{
	return self.bindings.remove_using_test(fn (binding, context) => image::in_image((void*)binding.handler, context), &base);
}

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
