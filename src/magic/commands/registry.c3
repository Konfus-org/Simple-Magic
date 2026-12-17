<* Binding handlers to commands and running them. *>
module magic::commands;
import std::collections::list, magic;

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
 Drop every binding whose handler lies in the library based at `base`.

 @param [&inout] self
 @return "how many were dropped"
*>
fn sz Registry.forget_library(&self, void* base)
{
	return self.bindings.remove_using_test(fn (binding, context) => library::holds_code((void*)binding.handler, context), &base);
}
