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
    String[] args; // The command line, which a warm reload reads again. Not owned.
    bool headless; // With no window and no renderer.
    uint frame_cap; // The largest number of frames in one second. 0 for no cap.
    ulong frame_limit; // The app exits after this number of frames. 0 for no limit.
    ulong frames; // The number of frames that ran.
    app::State state;
    app::Dirs dirs;
    app::Config config; // What the program gave, which a warm reload reads again.
    chrono::Frame frame;
    memory::Ledger memory; // The record of each engine allocation.
    debug::Log log;
    events::Registry events;
    commands::Runner commands;
    frame_rate_cmd::FrameRate frame_rate; // `--fps` starts it.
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
 Opens the app: log, events, the command line, gems, window, renderer and then the program, in that order.
 The first `update` runs the commands of the gems that the command line names.

 @param [&inout] self
 @param [in] args : "must stay in memory until the app closes"
 @require self.state == UNINITIALIZED : "the app is already open"
*>
fn void Application.open(&self, String[] args, app::Config config = {})
{
    app::Platform platform = config.platform ? *config.platform : DEFAULT_PLATFORM;
    *self = {
        .name = config.name ?: "Magic",
        .warm_reloads = self.warm_reloads,
        .args = args,
        .headless = config.headless,
        .dirs = config.dirs.root ? config.dirs : DEFAULT_DIRS,
        .config = config,
        .memory = { .backing = config.backing, .log = &self.log },
        .window = { .api = platform.window, .title = config.name, .backend = platform.backend, .log = &self.log },
        .input = { .api = platform.input, .backend = platform.backend },
        .clock = { .api = platform.clock, .backend = platform.backend },
        .files = { .api = platform.files, .backend = platform.backend },
        .libraries = { .api = platform.libraries, .backend = platform.backend, .log = &self.log },
        .renderer = { .api = platform.renderer, .backend = platform.backend, .log = &self.log },
    };

    // On the heap and not in the ledger, so that the log can report the leaks after all else is free.
    self.log.init(mem);
    if (config.logger) self.log.register(config.logger, config.logger_context);
    self.events.init(self.memory.allocator(EVENT));
    self.events.listen(self, &on_request_exit, APP_REQUEST_EXIT);

    // Each line uses what the lines before it set.
    self.commands.init(self, args);
    self.apis.init(self);
    self.gems.init(self);
    if (!self.headless)
    {
        self.window.open();
        self.renderer.api.init(&self.renderer, self.render_backend, &self.window);
    }

    self.state = RUNNING;
    // Last, so that the program gets no event before it is ready for one.
    if (config.hooks && &config.hooks.on_event) self.events.listen(self, &forward_event);
    if (config.hooks && &config.hooks.on_init) config.hooks.on_init(self);
}

<*
 Closes the app in the opposite order, then checks that the ledger balances.

 @param [&inout] self
 @require self.state != UNINITIALIZED : "the app is not open"
*>
fn void Application.close(&self)
{
    // Before the app closes anything, so that the hook can use each part.
    if (self.config.hooks && &self.config.hooks.on_exit) self.config.hooks.on_exit(self);

    // The renderer and the window run gem code, so they close before the gems unload.
    // The gems unload while the registries that they use are open.
    self.renderer.api.shutdown(&self.renderer);
    self.window.close();
    self.gems.unload_all();
    self.commands.free();
    self.apis.free();
    self.events.free();

    // The report is not in the assertion, because a release build leaves the assertion out.
    bool balanced = self.memory.report_leaks(&self.log);
    debug::@assert_true(
        &self.log,
        balanced,
        "Memory leak! The total allocated bytes does not equal the total de-allocated bytes."
    );
    self.log.free();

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
    self.frame_rate.update(&self.log, self.frame.dt);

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

    app::Hooks hooks = self.config.hooks;
    if (hooks && &hooks.on_update) hooks.on_update(self, self.frame.dt);

    for (; self.frame.accumulator >= chrono::FIXED_DT; self.frame.accumulator -= chrono::FIXED_DT)
    {
        if (hooks && &hooks.on_fixed_update) hooks.on_fixed_update(self, chrono::FIXED_DT);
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
fn int Application.run(&self, String[] args, app::Config config = {})
{
    self.open(args, config);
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
 Closes the app and opens it again with the same command line and the same config.

 @param [&inout] self
 @require self.state != UNINITIALIZED : "the app is not open"
*>
fn void Application.warm_reload(&self)
{
    app::Config config = self.config;
    String[] args = self.args;
    uint reloads = self.warm_reloads + 1;
    self.log.info("Warm reload %d: closing the app to open it again.", reloads);

    self.close();
    self.warm_reloads = reloads; // The close cleared the app, and the open keeps this field.
    self.open(args, config);
}

module magic::app @private;
import magic;

<*
 @param [&inout] listener : "the app"
 @param [in] sender
 @param [&in] evt
*>
fn bool forward_event(void* listener, void* sender, events::Event* evt)
{
    app::Application* app = listener;
    app.config.hooks.on_event(app, sender, evt);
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
