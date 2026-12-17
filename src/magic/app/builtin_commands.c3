<* The commands every app understands: --help, --name, --dirs and --window. *>
module magic::app @private;
import magic;

<* @param [&inout] self *>
fn void App.register_builtin_cmds(&self)
{
	self.cmds.bind(HELP, self, &on_cmd_help);
	self.cmds.bind(NAME, self, &on_cmd_name);
	self.cmds.bind(DIRS, self, &on_cmd_dirs);
	self.cmds.bind(WINDOW, self, &on_cmd_window);
}

<* @param [&in] cmd *>
fn bool on_cmd_help(void* listener, Cmd* cmd)
{
	log::info("h, help, Get info on available commands");
	log::info("n, name, Define name of application: --name <name>");
	log::info("w, window, Define window properties: --window <width> <height> <windowed|fullscreen>");
	log::info("d, dirs, Define directories: --dirs <root> <gems> <assets>");
	return true;
}

<*
 @param [&inout] listener : "the app"
 @param [&in] cmd
*>
fn bool on_cmd_name(void* listener, Cmd* cmd)
{
	if (cmd.args.len < 1)
	{
		log::warn("--name needs a value");
		return false;
	}
	App* app = listener;
	app.name = cmd.args[0];
	app.platform.state.name = app.name;
	return true;
}

<*
 @param [&inout] listener : "the app"
 @param [&in] cmd
*>
fn bool on_cmd_dirs(void* listener, Cmd* cmd)
{
	if (cmd.args.len < 3)
	{
		log::warn("--dirs needs 3 values");
		return false;
	}
	App* app = listener;
	app.dirs = { cmd.args[0], cmd.args[1], cmd.args[2] };
	return true;
}

<*
 @param [&inout] listener : "the app"
 @param [&in] cmd
*>
fn bool on_cmd_window(void* listener, Cmd* cmd)
{
	if (cmd.args.len < 3)
	{
		log::warn("--window needs 3 values");
		return false;
	}
	WindowMode? mode = platform::window_mode_named(cmd.args[2]);
	if (catch mode)
	{
		log::warn("--window: '%s' is not a window mode (windowed or fullscreen)", cmd.args[2]);
		return false;
	}
	Window* window = &((App*)listener).platform.state.window;
	window.size = { cmd.args[0].to_uint() ?? 0, cmd.args[1].to_uint() ?? 0 };
	window.mode = mode;
	return true;
}
