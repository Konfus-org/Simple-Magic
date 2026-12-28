<* The app: one instance of the engine, with its main loop and its lifecycle. *>
module magic::app;
import magic;

<* The app is in the ERROR state. *>
excuse FAILED;

<* The step of the lifecycle that the app is in. *>
enum State : char
{
    UNINITIALIZED,
    RUNNING,
    SUSPENDED,
    EXITING,
    RELOADING, // A warm reload is due.
    ERROR,
}

<* The folders of an app. *>
struct Dirs
{
    String root;
    String gem_folder;
    String asset_folder;
}

<* The engine instance, which owns each registry, the gem loader, the window, the input and the renderer. *>
struct Application
{
    // The registries and the gems point at an open app. Open it where it stays, and do not copy it.
    String name;
    uint warm_reloads; // The number of warm reloads in this run.
    String[] args; // A copy of the command line, which a warm reload reads again.
    bool headless; // With no window and no renderer.
    uint frame_cap; // The largest number of frames in one second. 0 for no cap.
    ulong frame_limit; // The app exits after this number of frames. 0 for no limit.
    ulong frames; // The number of frames that ran.
    app::State state;
    app::Dirs dirs;
    app::Hooks hooks; // The program that the app runs, if there is one. Not owned.
    chrono::Frame frame;
    memory::Ledger memory; // The record of each engine allocation.
    debug::Log log;
    events::Registry events;
    cli::Commands commands;
    gems::Apis apis;
    gems::Loader gems;
    platform::Window window;
    platform::Input input;
    platform::Clock clock;
    platform::Files files;
    platform::Libraries libraries;
    graphics::Renderer renderer;
    graphics::Backend render_backend; // The backend that the renderer must use. NONE lets the renderer select it.
}

<*
 Opens the app: memory, log, events, the command line, gems, window and renderer, in that order.

 @param [&inout] self
 @param [in] args : "the app keeps a copy"
 @require self.state == UNINITIALIZED : "the app is already open"
*>
fn void Application.open(&self, String[] args, app::Hooks hooks = null)
{
    *self = {
        .name = "Magic",
        .warm_reloads = self.warm_reloads,
        .dirs = { .root = ".", .gem_folder = "Gems", .asset_folder = "Assets" },
        .hooks = hooks,
        .memory.log = &self.log,
        .window = { .api = platform::WINDOW_DEFAULTS, .log = &self.log },
        .input = { .api = platform::INPUT_DEFAULTS },
        .clock = { .api = platform::CLOCK_DEFAULTS },
        .files = { .api = platform::FILES_DEFAULTS },
        .libraries = { .api = platform::LIBRARIES_DEFAULTS, .log = &self.log },
        .renderer = { .api = graphics::DEFAULTS, .log = &self.log },
    };

    // The log is first, so that each later step can log. A log with no logger writes to stdout.
    self.log.init(self.memory.allocator(LOGGING));
    self.events.init(self.memory.allocator(EVENT));
    self.apis.init(self.memory.allocator(DYNAMIC_LIBRARY), &self.log);
    self.commands.init(self.memory.allocator(APPLICATION), &self.log);

    // After the defaults, so that the program can change them. Before the command line, so that it wins.
    if (self.hooks && &self.hooks.on_init) self.hooks.on_init(self);

    // After on_init, which can install a backing allocator only while nothing is allocated.
    // The app owns the copy, because a warm reload reads it again.
    self.args = copy_args(args, self.memory.allocator(APPLICATION));
    self.commands.run(self, self.args);

    if (self.hooks && &self.hooks.on_event) self.events.listen_any(self, &forward_event);
    self.events.listen(APP_REQUEST_EXIT, self, &on_request_exit);

    self.apis.register(&self.window.api);
    self.apis.register(&self.input.api);
    self.apis.register(&self.clock.api);
    self.apis.register(&self.files.api);
    self.apis.register(&self.libraries.api);
    self.apis.register(&self.renderer.api);
    self.gems.init(self);
    self.gems.load_all(self.dirs.gem_folder);
    // After the gems, because a gem registers the commands of its options in on_load.
    self.commands.update(self);

    if (!self.headless)
    {
        self.window.open();
        self.renderer.api.init(&self.renderer, self.render_backend, &self.window);
    }

    self.state = RUNNING;
    if (self.hooks && &self.hooks.on_start) self.hooks.on_start(self);
}

<*
 Closes the app in the opposite order, then checks that the ledger balances.

 @param [&inout] self
 @require self.state != UNINITIALIZED : "the app is not open"
*>
fn void Application.close(&self)
{
    // The program, a gem or the command line can own the names, so the file copies them before one of those is gone.
    // The heap gives the memory, so that the ledger does not count it as a leak.
    debug::LogFile leak_file;
    leak_file.init(mem, &self.files, &self.clock, self.dirs.root, self.name);
    defer leak_file.free();

    // Before the app closes anything, so that the hook can use each part.
    if (self.hooks && &self.hooks.on_exit) self.hooks.on_exit(self);

    // The renderer and the window run gem code, so they close before the gems unload.
    // The gems unload while the registries that they use are open.
    self.renderer.api.shutdown(&self.renderer);
    self.window.close();
    self.gems.unload_all();
    self.commands.free();
    self.apis.free();
    self.events.free();
    free_args(self.args, self.memory.allocator(APPLICATION));

    // The log frees its list before the leak report, so that the ledger can balance.
    self.log.free();
    // The gem that writes the log file is unloaded, so the app writes a leak to the file.
    bool has_leak = self.memory.usage.total.live() != 0;
    if (has_leak)
    {
        self.log.init(mem);
        self.log.register(&debug::write_to_file, &leak_file);
    }
    // The report is not in the assertion, because a release build leaves the assertion out.
    bool balanced = self.memory.report_leaks(&self.log);
    debug::@assert_true(
        &self.log,
        balanced,
        "Memory leak! The total allocated bytes does not equal the total de-allocated bytes."
    );
    if (has_leak) self.log.free();

    *self = {};
}

<*
 Runs one frame.

 @param [&inout] self
 @return "false when the app is done, or when a warm reload is due"
 @return? FAILED : "the app entered the ERROR state"
*>
fn bool? Application.update(&self)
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

    chrono::Millis now = self.clock.timestamp();
    self.frame.next(now);
    self.commands.frame_rate.update(&self.log, self.frame.dt);

    // The events of the window go into the queue, which fires at the end of the frame.
    events::Event evt;
    while (self.window.poll_event(&evt)) self.events.queue(null, evt);

    // A headless app has no window that can close.
    if (!self.window.pump() && !self.headless) self.state = EXITING;

    self.input.update(self.window.size);
    // The backend returns false to skip a frame, such as when the window is minimized.
    if (!self.headless && self.renderer.api.begin_frame(&self.renderer, &self.window))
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
    // After the hooks and the events, which can queue a command. Before the gems, so that a command runs in the
    // gem that was loaded when the frame queued it.
    self.commands.update(self);
    // Last, so that a gem reloads between two frames.
    self.gems.update(now);

    if (self.frame_limit && ++self.frames >= self.frame_limit) self.state = EXITING;
    if (self.frame_cap)
    {
        chrono::Millis left = 1000.0 / self.frame_cap - (self.clock.timestamp() - now);
        if (left > 0) self.clock.sleep(left);
    }
    return true;
}

<*
 Opens the app, updates it until it is done, and closes it.

 @param [&inout] self
 @param [in] args
 @return "the exit code of the process: 1 if the app failed"
*>
fn int Application.run(&self, String[] args, app::Hooks hooks = null)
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
fn void Application.request_warm_reload(&self, String reason)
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
fn void Application.warm_reload(&self)
{
    app::Hooks hooks = self.hooks;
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
fn bool forward_event(void* listener, void* sender, events::Event* evt)
{
    app::Application* app = listener;
    app.hooks.on_event(app, sender, evt);
    return false; // The program hears the event, and the other listeners get it too.
}

<*
 @param [&inout] listener : "the app"
 @param [in] sender
 @param [&in] evt
*>
fn bool on_request_exit(void* listener, void* sender, events::Event* evt)
{
    ((app::Application*)listener).state = EXITING;
    return true;
}
