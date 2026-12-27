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
import magic;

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

struct App
{
    String name;
    State state;
    uint warm_reloads; // How many times this run has been warm reloaded.
    String[] args;     // The command line, copied: parsed again on a warm reload.
    Dirs dirs;
    bool headless;          // No window and no renderer: the loop runs until asked to exit, or for `frame_limit` frames.
    uint frame_cap;         // Frames per second to hold the loop to; 0 runs it flat out.
    ulong frame_limit;      // Exit after this many frames; 0 for no limit.
    ulong frames;           // How many frames have run.
    Backend render_backend; // What the renderer is asked to draw with; NONE leaves it to the renderer.
    Hooks hooks;       // The program it runs, if any. Not owned.
    Frame frame;
    Ledger memory;     // Every engine allocation is booked here.
    Log log;
    events::Registry events;
    Cli cli;           // The command line's options, and the frame rate report --fps asks for.
    Apis apis;
    gems::Loader gems;
    Platform platform;
    Renderer renderer;
    input::History input;
}

<*
 Bring the app up: memory, log, events, the command line, gems, platform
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
        .memory.log = &self.log,
        .platform = { .api = platform::DEFAULTS, .log = &self.log },
        .renderer = { .api = graphics::DEFAULTS, .log = &self.log },
    };

    // The log first, so everything after it can be heard. An empty log writes
    // to stdout itself; a logging gem's on_load is what replaces that.
    self.log.init(self.memory.allocator(LOGGING));
    self.events.init(self.memory.allocator(EVENT));
    self.apis.init(self.memory.allocator(DYNAMIC_LIBRARY), &self.log);

    // After the defaults, so an app may override them; before the command
    // line, so the command line overrides the app.
    if (self.hooks && &self.hooks.on_init) self.hooks.on_init(self);

    // Copied after on_init, which may install a backing allocator only while
    // nothing is allocated. The app owns its copy: a warm reload parses it again.
    self.args = copy_args(args, self.memory.allocator(APPLICATION));
    self.cli.run(self, self.args);

    if (self.hooks && &self.hooks.on_event) self.events.listen_any(self, &forward_event);
    self.events.listen(APP_REQUEST_EXIT, self, &on_request_exit);

    self.apis.register(&self.platform.api);
    self.apis.register(&self.renderer.api);
    self.gems.init(self);
    self.gems.load_all(self.dirs.gem_folder);

    if (!self.headless)
    {
        self.platform.setup();
        self.renderer.api.init(&self.renderer, self.render_backend, &self.platform.state);
    }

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
    self.renderer.api.shutdown(&self.renderer);
    self.platform.cleanup();
    self.gems.unload_all();
    self.apis.free();
    self.events.free();
    free_args(self.args, self.memory.allocator(APPLICATION)); // app.name may point into it.

    // The loggers go first: an empty log writes to stdout, so the leak report
    // below is still heard, and its list is freed in time to balance the books.
    self.log.free();
    $if env::COMPILER_SAFE_MODE:
        self.log.@check(self.memory.report_leaks(&self.log),
            "Memory leak! The total allocated bytes does not equal the total de-allocated bytes.");
    $endif

    *self = {};
}

<*
 Run one frame.

 @param [&inout] self
 @return "false once the app is done, or due a warm reload"
 @return? FAILED : "the app entered the ERROR state"
*>
fn bool? App.update(&self)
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
            self.log.error("Encountered an error! Shutting down...");
            return FAILED~;
    }

    Millis now = self.platform.timestamp();
    self.frame.next(now);
    self.cli.update(&self.log, self.frame.dt);

    // Platform events join the queue, to be fired at the end of the frame.
    Event evt;
    while (self.platform.poll_event(&evt)) self.events.queue(null, evt);

    // Headless, there is no window to have gone.
    if (!self.platform.pump() && !self.headless) self.state = EXITING;

    self.input.update(&self.platform.state.input, self.platform.state.window.size);
    // A false begin is the backend saying skip this frame (a minimized window, a swapchain not ready).
    if (!self.headless && self.renderer.api.begin_frame(&self.renderer, &self.platform.state))
    {
        self.renderer.api.draw_frame(&self.renderer, self.frame.dt);
        self.renderer.api.end_frame(&self.renderer);
    }

    if (self.hooks && &self.hooks.on_update) self.hooks.on_update(self, self.frame.dt);

    for (; self.frame.accumulator >= chrono::FIXED_DT; self.frame.accumulator -= chrono::FIXED_DT)
    {
        if (self.hooks && &self.hooks.on_fixed_update) self.hooks.on_fixed_update(self, chrono::FIXED_DT);
    }

    self.events.process_queue();
    // Last, between frames: a changed gem is reloaded with nothing of this frame in flight.
    self.gems.update(now);

    if (self.frame_limit && ++self.frames >= self.frame_limit) self.state = EXITING;
    if (self.frame_cap)
    {
        Millis left = 1000.0 / self.frame_cap - (self.platform.timestamp() - now);
        if (left > 0) self.platform.sleep(left);
    }
    return true;
}

<*
 Open, update until done, close. A warm reload closes and opens again in between.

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
        bool? running = self.update();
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
    self.log.info("Warm reload requested: %s. The app restarts at the end of this frame.", reason);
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
    self.log.info("Warm reload %d: closing the app to open it again.", reloads);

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

module magic::app @private;
import magic;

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
fn bool on_request_exit(void* listener, void* sender, Event* evt)
{
    ((App*)listener).state = EXITING;
    return true;
}
