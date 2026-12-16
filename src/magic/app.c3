<*
 The app: the one engine instance, its main loop and its lifecycle.

   fn int main(String[] args) => app::run(args, { .on_update = &update });
*>
module magic::app;
import std::collections::list;
import magic, magic::log, magic::memory, magic::events, magic::commands, magic::gems;
import magic::platform, magic::render, magic::input, magic::chrono;

enum AppState : char
{
	UNINITIALIZED,
	RUNNING,
	SUSPENDED,
	EXITING,
	ERROR,
}

excuse APP_FAILED;

struct AppDirs
{
	String root;
	String gem_folder;
	String asset_folder;
}

alias LifecycleFn = fn void();
alias EventFn = fn void(void* sender, Event* evt);
alias UpdateFn = fn void(Millis dt);

<* Every callback is optional. *>
struct AppCallbacks
{
	LifecycleFn on_init;      // After the defaults, before the command line.
	LifecycleFn on_start;     // Everything is up; the loop is about to run.
	EventFn on_event;         // Every event, ahead of any other listener.
	UpdateFn on_update;       // Once a frame.
	UpdateFn on_fixed_update; // At exactly chrono::FIXED_DT steps.
	LifecycleFn on_exit;      // Before any teardown.
}

struct App
{
	String name;
	AppState state;
	Frame frame;
	PlatformState platform;
	AppDirs dirs;
	Log log;
	EventRegistry events;
	CmdRegistry cmds;
	GemList gems;
	AppCallbacks callbacks;
}

<* The one app, in static storage: there to hand out before open and after close. *>
App the_app @private;
App* current @private = &the_app;

fn App* instance() => current;

<* A gem's copy of this module answers with the host's app. *>
fn void bind(App* host) => current = host ?: &the_app;

const Millis FPS_REPORT_INTERVAL = 30_000;
const double FPS_FLOOR = 30;

<*
 Bring the app up: log, events, commands, the command line, gems, platform
 and renderer, in that order.

 @require the_app.state == UNINITIALIZED : "the app is already open; there is only the one"
*>
fn App* open(String[] args, AppCallbacks callbacks = {})
{
	App* app = &the_app;
	app.callbacks = callbacks;

	// The log first, so everything after it can be heard. An empty log writes
	// to stdout itself; a logging gem's on_load is what replaces that.
	app.log.init();
	log::use(&app.log);
	app.events.init();
	events::use(&app.events);
	app.cmds.init();
	commands::use(&app.cmds);

	app.name = "Magic";
	app.dirs = { .root = ".", .gem_folder = "Gems", .asset_folder = "Assets" };

	// After the defaults, so an app may override them; before the command
	// line, so the command line overrides the app.
	if (app.callbacks.on_init) app.callbacks.on_init();

	register_builtin_cmds(app);
	commands::parse_cmd_line(args);

	if (app.callbacks.on_event) events::listen_any(app, &forward_event);
	events::listen(COMMAND_SENT, app, &on_command_sent);
	events::listen(APP_REQUEST_EXIT, app, &on_request_exit);

	gems::register_api(platform::current());
	gems::register_api(render::current());
	app.gems = gems::load_all(app.dirs.gem_folder, app);

	platform::setup(&app.platform);
	// TODO: make the backend configurable.
	render::init(VULKAN, &app.platform);

	app.state = RUNNING;
	if (app.callbacks.on_start) app.callbacks.on_start();
	return app;
}

<*
 Tear the app down in the reverse order, then check the memory books.

 @require app == &the_app : "close takes the app open returned"
 @require app.state != UNINITIALIZED : "the app is not open"
*>
fn void close(App* app)
{
	// Before any teardown, so every subsystem is still alive to hear it.
	if (app.callbacks.on_exit) app.callbacks.on_exit();

	// ORDER MATTERS: each step may still need the ones after it.
	events::use(null);
	app.events.free();
	commands::use(null);
	app.cmds.free();
	render::shutdown();
	platform::cleanup();
	gems::unload_all(&app.gems);
	gems::clear_slots();

	// The loggers go, but the log stays in use: an empty log writes to stdout,
	// so the leak report below is still heard, and its list is freed in time
	// to balance the books.
	app.log.free();
	$if env::COMPILER_SAFE_MODE:
		log::@check(memory::report_leaks(),
			"Memory leak! The total allocated bytes does not equal the total de-allocated bytes.");
	$endif
	log::use(null);

	*app = {};
	fps = {};
	input::reset();
}

<*
 Run one frame.

 @return "false once the app is done"
 @return? APP_FAILED : "the app entered the ERROR state"
*>
fn bool? pump(App* app)
{
	switch (app.state)
	{
		case RUNNING:
		case SUSPENDED:
			break;
		case UNINITIALIZED:
		case EXITING:
			return false;
		case ERROR:
			log::error("Encountered an error! Shutting down...");
			return APP_FAILED~;
	}

	app.frame.next();
	$if env::COMPILER_SAFE_MODE:
		watch_fps(app.frame.dt);
	$endif

	// Platform events join the queue, to be fired at the end of the frame.
	Event evt;
	while (platform::poll_event(&evt)) events::queue(null, evt);

	if (!platform::pump(&app.platform)) app.state = EXITING;

	input::update(&app.platform.input, app.platform.window.size);
	render::draw(app.frame.dt, &app.platform);

	if (app.callbacks.on_update) app.callbacks.on_update(app.frame.dt);

	for (; app.frame.accumulator >= chrono::FIXED_DT; app.frame.accumulator -= chrono::FIXED_DT)
	{
		if (app.callbacks.on_fixed_update) app.callbacks.on_fixed_update(chrono::FIXED_DT);
	}

	events::process_queue();
	return true;
}

<*
 Open, pump until done, close.

 @return "the process exit code: 1 if the app failed"
*>
fn int run(String[] args, AppCallbacks callbacks = {})
{
	App* app = open(args, callbacks);
	defer close(app);
	while (true)
	{
		bool? running = pump(app);
		if (catch running) return 1;
		if (!running) return 0;
	}
}

module magic::app @private;
import magic, magic::log, magic::events, magic::commands, magic::platform;

struct FpsWatch
{
	Millis window;
	usz frames;
}

FpsWatch fps;

<*
 Averaged over a window rather than judged frame by frame: one long frame is
 a hitch, a slow window is worth a warning.
*>
fn void watch_fps(Millis dt)
{
	fps.frames++;
	fps.window += dt;
	if (fps.window < FPS_REPORT_INTERVAL) return;
	double rate = fps.frames / (fps.window / 1000.0);
	log::info("FPS: %.1f", rate);
	if (rate < FPS_FLOOR) log::warn("FPS dropped below %d: running at %.1f.", (int)FPS_FLOOR, rate);
	fps = {};
}

fn bool forward_event(void* listener, void* sender, Event* evt)
{
	((App*)listener).callbacks.on_event(sender, evt);
	return false; // Hearing an event is not consuming it.
}

fn bool on_command_sent(void* listener, void* sender, Event* evt)
{
	bool handled = commands::run(evt.data.command);
	platform::update(&((App*)listener).platform);
	return handled;
}

fn bool on_request_exit(void* listener, void* sender, Event* evt)
{
	((App*)listener).state = EXITING;
	return true;
}

fn void register_builtin_cmds(App* app)
{
	commands::bind(HELP, app, &on_cmd_help);
	commands::bind(NAME, app, &on_cmd_name);
	commands::bind(DIRS, app, &on_cmd_dirs);
	commands::bind(WINDOW, app, &on_cmd_window);
}

fn bool on_cmd_help(void* listener, Cmd* cmd)
{
	log::info("h, help, Get info on available commands");
	log::info("n, name, Define name of application: --name <name>");
	log::info("w, window, Define window properties: --window <width> <height> <mode>");
	log::info("d, dirs, Define directories: --dirs <root> <gems> <assets>");
	return true;
}

fn bool on_cmd_name(void* listener, Cmd* cmd)
{
	if (cmd.args.len < 1)
	{
		log::warn("--name needs a value");
		return false;
	}
	App* app = listener;
	app.name = cmd.args[0];
	app.platform.name = app.name;
	return true;
}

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

fn bool on_cmd_window(void* listener, Cmd* cmd)
{
	if (cmd.args.len < 3)
	{
		log::warn("--window needs 3 values");
		return false;
	}
	WindowState* window = &((App*)listener).platform.window;
	window.size = { cmd.args[0].to_uint() ?? 0, cmd.args[1].to_uint() ?? 0 };
	window.mode = cmd.args[2].to_char() ?? 0;
	return true;
}
