<*
 Commands: things to do, from the command line or anywhere else.

 A command's name on the command line is its code's name in lower case, so
 adding a code to CmdCode is all it takes for the parser to recognise
 `--that-name` (and its first letter, `-t`). The C engine kept a hand-written
 strcmp chain in step with the enum; reflection keeps them in step instead.
*>
module magic::commands;
import std::collections::list, magic::log, magic::memory, magic::image;

enum CmdCode : uint
{
	NONE,
	HELP,
	NAME,
	DIRS,
	WINDOW,
}

struct Cmd
{
	CmdCode code;
	String[] args;
}

<*
 Answer true to mark the command handled, which stops it travelling further.

 @param [&in] cmd
*>
alias CmdHandler = fn bool(void* listener, Cmd* cmd);

struct Binding
{
	CmdCode code;
	void* listener;
	CmdHandler handler;
}

struct CmdRegistry
{
	List{Binding} bindings;
}

CmdRegistry* active @private;

<* @param [inout] cmds : "null disables binding and running" *>
fn void use(CmdRegistry* cmds) => active = cmds;
fn CmdRegistry* current() => active;

<* @param [&inout] self *>
fn void CmdRegistry.init(&self) => self.bindings.init(memory::allocator(APPLICATION), 0);
<* @param [&inout] self *>
fn void CmdRegistry.free(&self) => self.bindings.free();

<*
 Drop every binding whose handler lies in the image based at `base`.

 @param [&inout] self
 @return "how many were dropped"
*>
fn sz CmdRegistry.forget_image(&self, void* base)
{
	return self.bindings.remove_using_test(fn (binding, context) => image::in_image((void*)binding.handler, context), &base);
}

<*
 @require active != null : "no command registry is in use"
 @require [handler] handler != null : "handler must not be null"
*>
fn void bind(CmdCode code, void* listener, CmdHandler handler)
{
	active.bindings.push({ code, listener, handler });
}

fn void unbind(CmdCode code, void* listener, CmdHandler handler)
{
	if (!active) return;
	foreach (i, b : active.bindings)
	{
		if (b.code != code || b.listener != listener || b.handler != handler) continue;
		active.bindings.remove_at(i);
		return;
	}
}

<* @return "true if a handler took the command" *>
fn bool run(Cmd cmd)
{
	if (!active) return false;
	foreach (b : active.bindings)
	{
		if (b.code == cmd.code && b.handler(b.listener, &cmd)) return true;
	}
	return false;
}

<*
 Whether `name` (as typed, dashes stripped) names `code`: its whole name in
 lower case, or just its first letter.
*>
fn bool CmdCode.is_named(self, String name)
{
	String long_name = CmdCode::names[self.ordinal];
	if (name.len == 1) return name[0] == long_name[0].to_lower();
	if (name.len != long_name.len) return false;
	foreach (i, c : name)
	{
		if (c != long_name[i].to_lower()) return false;
	}
	return true;
}

<* The code `name` stands for, NONE if none. *>
fn CmdCode match(String name)
{
	foreach (code : CmdCode::values[1..])
	{
		if (code.is_named(name)) return code;
	}
	return NONE;
}

<*
 Walks argv (index 0, the program, skipped) yielding each command and the
 arguments that follow it. The first argument that is not a command ends it.
*>
struct CmdScanner
{
	String[] argv;
	usz index;
}

<* @param [in] argv *>
fn CmdScanner scan(String[] argv) => { argv, 1 };

fn bool is_cmd(String arg) @private => arg.len > 1 && arg[0] == '-';

<*
 @param [&inout] self
 @param [&out] name : "The command's name, its dashes stripped"
 @param [&out] args : "Its arguments, a view into argv"
*>
fn bool CmdScanner.next(&self, String* name, String[]* args)
{
	if (self.index >= self.argv.len || !is_cmd(self.argv[self.index])) return false;
	String arg = self.argv[self.index++];
	*name = arg[1] == '-' ? arg[2..] : arg[1..];
	usz first = self.index;
	while (self.index < self.argv.len && !is_cmd(self.argv[self.index])) self.index++;
	*args = self.argv[first:self.index - first];
	return true;
}

<*
 Runs every command on the command line, warning about any it does not know.

 @param [in] argv
*>
fn void parse_cmd_line(String[] argv)
{
	CmdScanner scanner = scan(argv);
	String name;
	String[] args;
	while (scanner.next(&name, &args))
	{
		CmdCode code = match(name);
		if (code == NONE)
		{
			log::warn("unknown option: %s", name);
			continue;
		}
		run({ code, args });
	}
}
