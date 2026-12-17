<*
 The app: the engine instance, its main loop and its lifecycle. It owns every
 registry, the gem loader, the platform and the renderer; gems and the
 program it runs reach all of them through it.

   struct Game (app::Hooks)
   {
       int score;
   }

   fn void Game.on_update(&self, App* app, Millis dt) @dynamic
   {
       if (app.input.is_key_pressed(SPACE)) self.score++;
   }

   fn int main(String[] args)
   {
       Game game;
       App app;
       return app.run(args, &game);
   }

 An open app is pointed at by its registries and gems: open it where it is
 going to stay, and do not copy it.
*>
module magic::app;
import std::collections::list;
import magic, magic::log, magic::memory, magic::events, magic::commands, magic::gems;
import magic::platform, magic::render, magic::input, magic::chrono;

enum State : char
{
	UNINITIALIZED,
	RUNNING,
	SUSPENDED,
	EXITING,
	RELOADING, // A warm reload is due: the loop closes the app and opens it again.
	ERROR,
}

excuse FAILED;

struct Dirs
{
	String root;
	String gem_folder;
	String asset_folder;
}

<*
 The program the app runs: implement the hooks it needs on a type of its own,
 which keeps whatever it wants across frames (and across warm reloads, since
 it lives outside the engine). Every hook is optional and is handed the app.
*>
interface Hooks
{
	<* After the defaults, before the command line. @param [&inout] app *>
	fn void on_init(App* app) @optional;
	<* Everything is up; the loop is about to run. @param [&inout] app *>
	fn void on_start(App* app) @optional;
	<*
	 Every event, ahead of any other listener.

	 @param [&inout] app
	 @param [&in] evt
	*>
	fn void on_event(App* app, void* sender, Event* evt) @optional;
	<* Once a frame. @param [&inout] app *>
	fn void on_update(App* app, Millis dt) @optional;
	<* At exactly chrono::FIXED_DT steps. @param [&inout] app *>
	fn void on_fixed_update(App* app, Millis dt) @optional;
	<* Before any teardown. @param [&inout] app *>
	fn void on_exit(App* app) @optional;
}

<*
 Frame rate, averaged over a window rather than judged frame by frame: one
 long frame is a hitch, a slow window is worth a warning.
*>
struct FpsWatch
{
	Millis window;
	usz frames;
}

const Millis FPS_REPORT_INTERVAL = 30_000;
const double FPS_FLOOR = 30;

struct App
{
	String name;
	State state;
	uint warm_reloads; // How many times this run has been warm reloaded.
	String[] args;     // The command line, copied: parsed again on a warm reload.
	Dirs dirs;
	Hooks hooks;       // The program it runs, if any. Not owned.
	Frame frame;
	FpsWatch fps;
	Log log;
	events::Registry events;
	commands::Registry cmds;
	SlotRegistry slots;
	gems::Loader gems;
	Platform platform;
	Renderer renderer;
	input::History input;
}

<*
 Bring the app up: log, events, commands, the command line, gems, platform
 and renderer, in that order.

 @param [&inout] self
 @param [in] args : "copied: the app keeps its own"
 @require self.state == UNINITIALIZED : "the app is already open"
*>
fn void App.open(&self, String[] args, Hooks hooks = null)
{
	*self = {
		.name = "Magic",
		.warm_reloads = self.warm_reloads,
		.dirs = { .root = ".", .gem_folder = "Gems", .asset_folder = "Assets" },
		.hooks = hooks,
		.platform.api = platform::DEFAULTS,
		.renderer.api = render::DEFAULTS,
	};

	// The log first, so everything after it can be heard. An empty log writes
	// to stdout itself; a logging gem's on_load is what replaces that.
	self.log.init();
	log::use(&self.log);
	self.events.init();
	self.cmds.init();
	self.slots.init();

	// After the defaults, so an app may override them; before the command
	// line, so the command line overrides the app.
	if (self.hooks && &self.hooks.on_init) self.hooks.on_init(self);

	// Copied after on_init, which may install a backing allocator only while
	// nothing is allocated. The app owns its copy: a warm reload parses it again.
	self.args = copy_args(args, memory::allocator(APPLICATION));
	self.register_builtin_cmds();
	self.cmds.run_cmd_line(self.args);

	if (self.hooks && &self.hooks.on_event) self.events.listen_any(self, &forward_event);
	self.events.listen(COMMAND_SENT, self, &on_command_sent);
	self.events.listen(APP_REQUEST_EXIT, self, &on_request_exit);

	self.slots.register_api(&self.platform.api);
	self.slots.register_api(&self.renderer.api);
	self.gems.init(self);
	self.gems.load_all(self.dirs.gem_folder);

	self.platform.setup();
	// TODO: make the backend configurable.
	self.renderer.init(VULKAN, &self.platform.state);

	self.state = RUNNING;
	if (self.hooks && &self.hooks.on_start) self.hooks.on_start(self);
}

<*
 Tear the app down in the reverse order, then check the memory books.

 @param [&inout] self
 @require self.state != UNINITIALIZED : "the app is not open"
*>
fn void App.close(&self)
{
	// Before any teardown, so every subsystem is still alive to hear it.
	if (self.hooks && &self.hooks.on_exit) self.hooks.on_exit(self);

	// ORDER MATTERS. The renderer and platform run on gem code, so they go
	// first; the gems go while the registries they unregister from are alive.
	self.renderer.shutdown();
	self.platform.cleanup();
	self.gems.unload_all();
	self.slots.free();
	self.events.free();
	self.cmds.free();
	free_args(self.args, memory::allocator(APPLICATION)); // app.name may point into it.

	// The loggers go, but the log stays in use: an empty log writes to stdout,
	// so the leak report below is still heard, and its list is freed in time
	// to balance the books.
	self.log.free();
	$if env::COMPILER_SAFE_MODE:
		log::@check(memory::current().report_leaks(),
			"Memory leak! The total allocated bytes does not equal the total de-allocated bytes.");
	$endif
	log::use(null);

	*self = {};
}

<*
 Run one frame.

 @param [&inout] self
 @return "false once the app is done, or due a warm reload"
 @return? FAILED : "the app entered the ERROR state"
*>
fn bool? App.pump(&self)
{
	switch (self.state)
	{
		case RUNNING:
		case SUSPENDED:
			break;
		case UNINITIALIZED:
		case EXITING:
		case RELOADING:
			return false;
		case ERROR:
			log::error("Encountered an error! Shutting down...");
			return FAILED~;
	}

	Millis now = self.platform.timestamp();
	self.frame.next(now);
	$if env::COMPILER_SAFE_MODE:
		self.fps.watch(self.frame.dt);
	$endif

	// Platform events join the queue, to be fired at the end of the frame.
	Event evt;
	while (self.platform.poll_event(&evt)) self.events.queue(null, evt);

	if (!self.platform.pump()) self.state = EXITING;

	self.input.update(&self.platform.state.input, self.platform.state.window.size);
	self.renderer.draw(self.frame.dt, &self.platform.state);

	if (self.hooks && &self.hooks.on_update) self.hooks.on_update(self, self.frame.dt);

	for (; self.frame.accumulator >= chrono::FIXED_DT; self.frame.accumulator -= chrono::FIXED_DT)
	{
		if (self.hooks && &self.hooks.on_fixed_update) self.hooks.on_fixed_update(self, chrono::FIXED_DT);
	}

	self.events.process_queue();
	// Last, between frames: a changed gem is reloaded with nothing of this frame in flight.
	self.gems.pump(now);
	return true;
}

<*
 Open, pump until done, close. A warm reload closes and opens again in between.

 @param [&inout] self
 @param [in] args
 @return "the process exit code: 1 if the app failed"
*>
fn int App.run(&self, String[] args, Hooks hooks = null)
{
	self.open(args, hooks);
	defer self.close();
	while (true)
	{
		bool? running = self.pump();
		if (catch running) return 1;
		if (running) continue;
		if (self.state != RELOADING) return 0;
		self.warm_reload();
	}
}

<*
 Ask for a warm reload: at the end of this frame the loop closes the app and
 opens it again. Ignored unless the app is running.

 @param [&inout] self
 @param reason : "why, for the log"
*>
fn void App.request_warm_reload(&self, String reason)
{
	if (self.state != RUNNING && self.state != SUSPENDED) return;
	log::info("Warm reload requested: %s. The app restarts at the end of this frame.", reason);
	self.state = RELOADING;
}

<*
 Close the app and open it again with the same command line and hooks.
 Every gem is unloaded and loaded fresh from disk, every engine allocation is
 freed and the books are checked, and the loop starts over: for what cannot
 be hot reloaded. What the hooks keep outside the engine carries
 over, and `warm_reloads` lets them tell a warm reload from the first run.

 @param [&inout] self
 @require self.state != UNINITIALIZED : "the app is not open"
*>
fn void App.warm_reload(&self)
{
	Hooks hooks = self.hooks;
	uint reloads = self.warm_reloads + 1;
	log::info("Warm reload %d: closing the app to open it again.", reloads);

	@pool()
	{
		// The app's own copy of the command line goes with it: carry a
		// temporary one across the close.
		String[] args = copy_args(self.args, tmem);
		self.close();
		self.warm_reloads = reloads; // close cleared the app; open keeps this.
		self.open(args, hooks);
	};
}

<* @param [&inout] self *>
fn void FpsWatch.watch(&self, Millis dt)
{
	self.frames++;
	self.window += dt;
	if (self.window < FPS_REPORT_INTERVAL) return;
	double rate = self.frames / (self.window / 1000.0);
	log::info("FPS: %.1f", rate);
	if (rate < FPS_FLOOR) log::warn("FPS dropped below %d: running at %.1f.", (int)FPS_FLOOR, rate);
	*self = {};
}

module magic::app @private;
import magic, magic::log, magic::events, magic::commands, magic::platform;

<*
 A deep copy of `args`: the array and every string in it.

 @param [in] args
*>
fn String[] copy_args(String[] args, Allocator allocator)
{
	String[] copy = alloc::new_array(allocator, String, args.len);
	foreach (i, arg : args) copy[i] = arg.copy(allocator);
	return copy;
}

<* @param [inout] args *>
fn void free_args(String[] args, Allocator allocator)
{
	foreach (arg : args) arg.free(allocator);
	alloc::free(allocator, args.ptr);
}

<* @param [&inout] self *>
fn void App.register_builtin_cmds(&self)
{
	self.cmds.bind(HELP, self, &on_cmd_help);
	self.cmds.bind(NAME, self, &on_cmd_name);
	self.cmds.bind(DIRS, self, &on_cmd_dirs);
	self.cmds.bind(WINDOW, self, &on_cmd_window);
}

<*
 @param [&inout] listener : "the app"
 @param [&in] evt
*>
fn bool forward_event(void* listener, void* sender, Event* evt)
{
	App* app = listener;
	app.hooks.on_event(app, sender, evt);
	return false; // Hearing an event is not consuming it.
}

<*
 @param [&inout] listener : "the app"
 @param [&in] evt
*>
fn bool on_command_sent(void* listener, void* sender, Event* evt)
{
	App* app = listener;
	bool handled = app.cmds.run(evt.data.command);
	app.platform.update();
	return handled;
}

<*
 @param [&inout] listener : "the app"
 @param [&in] evt
*>
fn bool on_request_exit(void* listener, void* sender, Event* evt)
{
	((App*)listener).state = EXITING;
	return true;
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
