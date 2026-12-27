<*
 The command line's options: --help, --name, --window, and --fps, which logs
 the frame rate.

 The app runs the command line once its gems are loaded, so the options this
 gem binds in on_load are in place by then.
*>
module cli;
import std::collections::list, magic;

const double FPS_DEFAULT_SECONDS = 30;
const double FPS_FLOOR = 30;

// The frame rate is averaged over a window rather than judged frame by frame:
// one long frame is a hitch, a slow window is worth a warning.
bool fps_on @private;       // Set by --fps.
Millis fps_interval @private; // How long a window is.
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
			log::info("f, fps, Log the frame rate: --fps [seconds between reports, default %d]", (int)FPS_DEFAULT_SECONDS);
			return true;
		case FPS:
			double seconds = args.len ? args[0].to_double() ?? -1.0 : FPS_DEFAULT_SECONDS;
			if (seconds < 0)
			{
				log::warn("--fps: '%s' is not a number of seconds", args[0]);
				return false;
			}
			fps_on = true;
			fps_interval = seconds * 1000;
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
	owner.cmds.bind(FPS, owner, &on_cmd);
}

<* @param [&inout] owner *>
fn void on_unload(App* owner)
{
	owner.cmds.unbind(HELP, owner, &on_cmd);
	owner.cmds.unbind(NAME, owner, &on_cmd);
	owner.cmds.unbind(WINDOW, owner, &on_cmd);
	owner.cmds.unbind(FPS, owner, &on_cmd);
}

<*
 The command line is not run again for a hot reload, so what --fps set is
 handed to the new library.

 @param [&in] owner
 @param [&inout] state
*>
fn void on_reload(App* owner, List{char}* state)
{
	if (fps_on) state.push_all(((char*)&fps_interval)[:Millis::size]);
}

<*
 @param [&in] owner
 @param [&inout] state
*>
fn void on_reloaded(App* owner, List{char}* state)
{
	if (state.len() != Millis::size) return;
	fps_on = true;
	mem::copy(&fps_interval, state.array_view().ptr, Millis::size);
}

<* @param [&in] owner *>
fn void on_update(App* owner, Millis dt)
{
	if (!fps_on) return;
	fps_frames++;
	fps_window += dt;
	if (fps_window <= 0 || fps_window < fps_interval) return;
	double rate = fps_frames / (fps_window / 1000.0);
	log::info("FPS: %.1f", rate);
	if (rate < FPS_FLOOR) log::warn("FPS dropped below %d: running at %.1f.", (int)FPS_FLOOR, rate);
	fps_frames = 0;
	fps_window = 0;
}

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "CLI", "1.0", "Command-line options: help, name, window and fps", "Jeremy Hummel",
		hooks: {
			.on_load = &on_load,
			.on_reload = &on_reload,
			.on_reloaded = &on_reloaded,
			.on_unload = &on_unload,
			.on_update = &on_update,
		});
	return &desc;
}
