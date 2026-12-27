<* The app: one instance of the engine, with its main loop and its lifecycle. *>
module magic::app;
import magic;

<* The app is in the ERROR state. *>
excuse FAILED;

enum State : char
{
    UNINITIALIZED,
    RUNNING,
    SUSPENDED,
    EXITING,
    RELOADING, // A warm reload is due: the loop closes the app and opens it again.
    ERROR,
}

<* The folders of an app. *>
struct Dirs
{
    String root;
    String gem_folder;
    String asset_folder;
}

<* The engine instance, which owns each registry, the gem loader, the platform and the renderer. *>
struct App
{
    // The registries and the gems point at an open app. Open it where it stays, and do not copy it.
    String name;
    State state;
    uint warm_reloads; // How many times this run has been warm reloaded.
    String[] args;     // The command line, copied: parsed again on a warm reload.
    Dirs dirs;
    bool headless;          // No window and no renderer. The loop runs until an exit, or for `frame_limit` frames.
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
 Opens the app: memory, log, events, the command line, gems, platform and renderer, in that order.

 @param [&inout] self
 @param [in] args : "the app keeps a copy"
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

    // The log is first, so that each later step can log. A log with no logger writes to stdout.
    self.log.init(self.memory.allocator(LOGGING));
    self.events.init(self.memory.allocator(EVENT));
    self.apis.init(self.memory.allocator(DYNAMIC_LIBRARY), &self.log);

    // After the defaults, so that the program can change them. Before the command line, so that it wins.
    if (self.hooks && &self.hooks.on_init) self.hooks.on_init(self);

    // After on_init, which can install a backing allocator only while nothing is allocated.
    // The app owns the copy, because a warm reload reads it again.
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
 Closes the app in the opposite order, then checks that the ledger balances.

 @param [&inout] self
 @require self.state != UNINITIALIZED : "the app is not open"
*>
fn void App.close(&self)
{
    // Before the app closes anything, so that the hook can use each part.
    if (self.hooks && &self.hooks.on_exit) self.hooks.on_exit(self);

    // The renderer and the platform run gem code, so they close before the gems unload.
    // The gems unload while the registries that they use are open.
    self.renderer.api.shutdown(&self.renderer);
    self.platform.cleanup();
    self.gems.unload_all();
    self.apis.free();
    self.events.free();
    free_args(self.args, self.memory.allocator(APPLICATION)); // app.name may point into it.

    // The log frees its list before the leak report, so that the ledger can balance.
    // A log with no logger writes to stdout, so the report is not lost.
    self.log.free();
    $if env::COMPILER_SAFE_MODE:
        self.log.@check(self.memory.report_leaks(&self.log),
            "Memory leak! The total allocated bytes does not equal the total de-allocated bytes.");
    $endif

    *self = {};
}

<*
 Runs one frame.

 @param [&inout] self
 @return "false when the app is done, or when a warm reload is due"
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

    // The events of the platform go into the queue, which fires at the end of the frame.
    Event evt;
    while (self.platform.poll_event(&evt)) self.events.queue(null, evt);

    // A headless app has no window that can close.
    if (!self.platform.pump() && !self.headless) self.state = EXITING;

    self.input.update(&self.platform.state.input, self.platform.state.window.size);
    // The backend returns false to skip a frame, such as when the window is minimized.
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
    // Last, so that a gem reloads between two frames.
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
 Opens the app, updates it until it is done, and closes it.

 @param [&inout] self
 @param [in] args
 @return "the exit code of the process: 1 if the app failed"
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
 Asks for a warm reload at the end of this frame, if the app is running.

 @param [&inout] self
 @param reason : "the cause, for the log"
*>
fn void App.request_warm_reload(&self, String reason)
{
    if (self.state != RUNNING && self.state != SUSPENDED) return;
    self.log.info("Warm reload requested: %s. The app restarts at the end of this frame.", reason);
    self.state = RELOADING;
}

<*
 Closes the app and opens it again with the same command line and the same hooks.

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
        // The close frees the command line of the app, so a temporary copy goes to the open.
        String[] args = copy_args(self.args, tmem);
        self.close();
        self.warm_reloads = reloads; // The close cleared the app, and the open keeps this field.
        self.open(args, hooks);
    };
}

module magic::app @private;
import magic;

<*
 Copies the array `args` and each string in it.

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
 @param [in] sender
 @param [&in] evt
*>
fn bool forward_event(void* listener, void* sender, Event* evt)
{
    App* app = listener;
    app.hooks.on_event(app, sender, evt);
    return false; // The program hears the event, and the other listeners get it too.
}

<*
 @param [&inout] listener : "the app"
 @param [in] sender
 @param [&in] evt
*>
fn bool on_request_exit(void* listener, void* sender, Event* evt)
{
    ((App*)listener).state = EXITING;
    return true;
}
