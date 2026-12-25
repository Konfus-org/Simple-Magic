<* The commands every app understands: --help, --name, --dirs and --window. *>
module magic::app @private;
import magic;

<*
 @param [&inout] listener : "the app"
 @param [&in] cmd
*>
fn bool on_builtin_cmd(void* listener, Cmd* cmd)
{
	App* app = listener;
	String[] args = cmd.args;
	switch (cmd.code)
	{
		case HELP:
			log::info("h, help, Get info on available commands");
			log::info("n, name, Define name of application: --name <name>");
			log::info("w, window, Define window properties: --window <width> <height> <windowed|fullscreen>");
			log::info("d, dirs, Define directories: --dirs <root> <gems> <assets>");
			return true;
		case NAME:
			if (args.len < 1)
			{
				log::warn("--name needs a value");
				return false;
			}
			app.name = args[0];
			app.platform.state.name = app.name;
			return true;
		case DIRS:
			if (args.len < 3)
			{
				log::warn("--dirs needs 3 values");
				return false;
			}
			app.dirs = { args[0], args[1], args[2] };
			return true;
		case WINDOW:
			if (args.len < 3)
			{
				log::warn("--window needs 3 values");
				return false;
			}
			WindowMode? mode = platform::window_mode_named(args[2]);
			if (catch mode)
			{
				log::warn("--window: '%s' is not a window mode (windowed or fullscreen)", args[2]);
				return false;
			}
			app.platform.state.window.size = { args[0].to_uint() ?? 0, args[1].to_uint() ?? 0 };
			app.platform.state.window.mode = mode;
			return true;
		default:
			return false;
	}
}
