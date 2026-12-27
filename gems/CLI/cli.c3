<*
 The command line's options (--help, --name, --window) and, in debug builds,
 a frame-rate report in the log.

 The app runs the command line once its gems are loaded, so the options this
 gem binds in on_load are in place by then.
*>
module cli;
import magic;

const Millis FPS_REPORT_INTERVAL = 30_000;
const double FPS_FLOOR = 30;

// The frame rate is averaged over a window rather than judged frame by frame:
// one long frame is a hitch, a slow window is worth a warning.
Millis fps_window @private;
usz fps_frames @private;

<*
 @param [&inout] listener : "the app"
 @param [&in] cmd
*>
fn bool on_cmd(void* listener, Cmd* cmd)
{
	App* app = listener;
	String[] args = cmd.args;
	switch (cmd.code)
	{
		case HELP:
			log::info("h, help, Get info on available commands");
			log::info("n, name, Define name of application: --name <name>");
			log::info("w, window, Define window properties: --window <width> <height> <windowed|fullscreen>");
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

<* @param [&inout] owner *>
fn void on_load(App* owner)
{
	owner.cmds.bind(HELP, owner, &on_cmd);
	owner.cmds.bind(NAME, owner, &on_cmd);
	owner.cmds.bind(WINDOW, owner, &on_cmd);
}

<* @param [&inout] owner *>
fn void on_unload(App* owner)
{
	owner.cmds.unbind(HELP, owner, &on_cmd);
	owner.cmds.unbind(NAME, owner, &on_cmd);
	owner.cmds.unbind(WINDOW, owner, &on_cmd);
}

<* @param [&in] owner *>
fn void on_update(App* owner, Millis dt)
{
	$if env::COMPILER_SAFE_MODE:
		fps_frames++;
		fps_window += dt;
		if (fps_window < FPS_REPORT_INTERVAL) return;
		double rate = fps_frames / (fps_window / 1000.0);
		log::info("FPS: %.1f", rate);
		if (rate < FPS_FLOOR) log::warn("FPS dropped below %d: running at %.1f.", (int)FPS_FLOOR, rate);
		fps_frames = 0;
		fps_window = 0;
	$endif
}

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "CLI", "1.0", "Command-line options and a frame-rate report", "Jeremy Hummel",
		hooks: { .on_load = &on_load, .on_unload = &on_unload, .on_update = &on_update });
	return &desc;
}
