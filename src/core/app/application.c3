<* The app: one instance of the engine, with its main loop and its lifecycle. *>
module magic::app;
import magic;

// --- Constants and faults ---

<* The app is in the ERROR state. *>
excuse FAILED;

<* The largest number of turns in one second of an app that has a window and draws nothing, such as a minimized one. *>
const uint IDLE_FRAME_CAP = 60;

// --- Types ---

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

<* The engine instance, which owns each registry, the gem loader, and each part that a program or a gem uses. *>
struct Application
{
    // The registries and the gems point at an open app. Open it where it stays, and do not copy it.

    // What the program and the command line ask for.
    String name;
    String[] args; // The command line, which a warm reload reads again. Not owned.
    app::Dirs dirs;
    app::Config config; // What the program gave, which a warm reload reads again.
    ulong frame_limit; // The number of frames that are left before the app exits. 0 for no limit.
    uint frame_cap; // The largest number of frames in one second. 0 for no cap.
    graphics::Backend render_backend; // The backend that the renderer must use. NONE lets the renderer select it.
    bool headless; // With no window and no renderer.
    assets::BakeRequest bake; // If it is due, the app only bakes its assets.

    // Where the app is in its run.
    chrono::Frame frame;
    app::State state;

    // The parts of the engine.
    memory::Ledger memory; // The record of each engine allocation.
    debug::Log log;
    events::Registry events;
    cli::Runner commands;
    gems::Apis apis;
    assets::Registry assets;
    gems::Loader gems;

    // The parts that a gem can replace.
    platform::Window window;
    String window_title; // What `window.title` points at after `write_title`. Owned.
    chrono::Millis next_title; // When the title gets a new frame rate. 0 before the first frame.
    platform::Input input;
    platform::Clock clock;
    platform::FileSystem files;
    platform::Libraries libraries;
    platform::Threads threads;
    graphics::ShaderCompiler shader_compiler;
    graphics::Renderer renderer;
    ecs::World world;
}

// --- Public API ---

<*
 Opens the app: the command line, log, events, assets, gems, window, renderer and then the program, in that order.
 The first `try_update` runs the commands of the gems that the command line names.

 @param [&inout] self
 @param [in] args : "must stay in memory until the app closes"
 @require self.state == UNINITIALIZED : "the app is already open"
*>
fn void Application.open(&self, String[] args, app::Config config = {})
{
    app::Platform platform = config.platform ? *config.platform : DEFAULT_PLATFORM;
    *self = {
        .name = config.name ?: "Magic",
        .args = args,
        .headless = config.headless,
        .dirs = config.dirs.root ? config.dirs : DEFAULT_DIRS,
        .config = config,
        .window = { .api = platform.window, .backend = platform.backend },
        .input = { .api = platform.input, .backend = platform.backend },
        .clock = { .api = platform.clock, .backend = platform.backend },
        .files = { .api = platform.files, .backend = platform.backend },
        .libraries = { .api = platform.libraries, .backend = platform.backend },
        .threads = { .api = platform.threads, .backend = platform.backend },
        .shader_compiler = { .api = platform.shader_compiler, .backend = platform.backend },
        .renderer = { .api = platform.renderer, .backend = platform.backend },
        .world = { .entities = platform.entities, .backend = platform.backend },
    };

    // Each line uses what the lines before it set. The log keeps the lines of the parts before it for its init.
    if (config.hooks && &config.hooks.on_open) config.hooks.on_open(self);
    self.memory.init(config.backing);
    self.files.init(self.memory.allocator(PLATFORM));
    self.threads.init(self.memory.allocator(PLATFORM));
    self.commands.init(self, args);
    self.log.init(&self.files, &self.clock, self.dirs.root, self.name);
    self.events.init(self.memory.allocator(EVENT));
    self.events.register(self, &on_request_exit);
    self.apis.init(self);
    // Before the gems, which can register a loader and load an asset. The search for the assets thus uses the default
    // `FileSystem`, and a gem that replaces `FileSystem` must have the same files.
    if (build::HOT_RELOAD && self.dirs.asset_folder.len && self.files.has_dir(self.dirs.asset_folder))
    {
        // Before the search, so that a file that changes during it is a change.
        self.files.watch(self.dirs.asset_folder, &self.assets, &on_asset_file_changed);
    }
    self.assets.init(
        self.memory.allocator(ASSET),
        &self.files,
        &self.log,
        self.dirs.asset_folder,
        &self.events,
        &self.shader_compiler
    );
    self.assets.loads_nothing = self.bake.is_due;
    // Before the gems, which can register a component type.
    self.world.init(self.memory.allocator(ENTITY), &self.assets, &self.log);
    self.renderer.init(self.memory.allocator(RENDERING), &self.assets, &self.log);
    self.gems.init(self);

    if (!self.headless)
    {
        self.write_title();
        self.window.open();
        self.renderer.api.init(&self.renderer, self.render_backend, &self.window);
    }

    self.state = RUNNING;

    // Last, so that the program gets no event before it is ready for one.
    if (config.hooks && &config.hooks.on_event)
    {
        self.events.register(self, &forward_event);
    }
    if (config.hooks && &config.hooks.on_init) config.hooks.on_init(self);

    // After the program, which can register a loader.
    $if build::IS_CHECKED:
        if (self.bake.is_due && self.state != ERROR) self.state = self.bake_assets() ? EXITING : ERROR;
    $endif
}

<*
 Closes the app in the opposite order, then checks that the ledger balances.

 @param [&inout] self
 @require self.state != UNINITIALIZED : "the app is not open"
*>
fn void Application.close(&self)
{
    // Before the app closes anything, so that the hook can use each part.
    if (self.config.hooks && &self.config.hooks.on_exit)
    {
        self.config.hooks.on_exit(self);
    }

    // The renderer and the window run gem code, so they close before the gems unload.
    // The gems unload while the registries that they use are open.
    self.close_window();
    self.renderer.free();
    self.window_title.free(self.memory.allocator(APPLICATION));
    // The entities are in a gem.
    self.world.unload_all();
    self.gems.unload_all(self);
    self.world.free();
    self.assets.free();
    self.commands.free();
    self.apis.free();
    self.events.free();
    self.files.free();

    self.memory.free(&self.log, "the app");
    self.log.free();

    *self = {};
}

<*
 Closes the window, after the renderer that draws on it. The opposite order leaks what the renderer holds of the window.

 @param [&inout] self
*>
fn void Application.close_window(&self)
{
    self.renderer.close();
    self.window.close();
}

<*
 Gives the app a copy of `name`, and shows it in the title of the window if the app is open.

 @param [&inout] self
*>
fn void Application.rename(&self, String name)
{
    self.name = self.commands.keep(name);
    if (self.state != RUNNING) return; // The window is not open yet, and it opens with this name.
    self.write_title();
    self.window.apply();
}

<*
 Gives the window its title: the name of the app, and also the build configuration and the frame rate if the build is
 not a release. `Window.apply` shows it.

 @param [&inout] self
*>
fn void Application.write_title(&self)
{
    Allocator allocator = self.memory.allocator(APPLICATION);
    self.window_title.free(allocator);
    self.window_title = build::IS_CHECKED
        ? string::format(allocator, "%s | %s | %.0f FPS", self.name, build::MODE, self.frame.rate())
        : self.name.copy(allocator);
    self.window.title = self.window_title;
}

<*
 Runs one frame.

 @param [&inout] self
 @return "false when the app is done, or when a warm reload is due"
 @return? FAILED : "the app entered the ERROR state"
*>
fn bool? Application.try_update(&self)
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

    // Before the pump, which says if one of the events closed the window.
    self.gems.update_gems();

    // A headless app has no window that can close.
    if (!self.window.pump() && !self.headless) self.state = EXITING;

    self.input.update(self.window.size);

    app::Hooks hooks = self.config.hooks;
    if (hooks && &hooks.on_update) hooks.on_update(self, self.frame.dt);

    for (; self.frame.accumulator >= chrono::FIXED_DT; self.frame.accumulator -= chrono::FIXED_DT)
    {
        if (hooks && &hooks.on_fixed_update)
        {
            hooks.on_fixed_update(self, chrono::FIXED_DT);
        }
    }

    self.events.process_queue();
    // After the hooks and the events, which can queue a command. Before the gems, so that a command runs in the
    // gem that was loaded when the frame queued it.
    self.commands.process_queue(self);

    // After each change of this turn, because `present` waits for the GPU: the next turn then starts with new input.
    // An app that exits or reloads draws no more, so that it does not wait for the GPU first.
    bool is_live = self.state == RUNNING || self.state == SUSPENDED;
    bool is_drawn = is_live && !self.headless && self.renderer.draw(&self.window, &self.world);

    if (is_live) self.refresh_title(now);

    // Last, so that a gem or an asset reloads between two frames.
    self.files.update(now);
    self.world.reload();
    self.gems.update(self);

    if (self.frame_limit && --self.frame_limit == 0) self.state = EXITING;
    uint cap = is_live ? self.frame_cap : 0;
    // With no `present`, nothing else holds the loop back.
    if (is_live && !is_drawn && !self.headless) cap = cap ? min(cap, IDLE_FRAME_CAP) : IDLE_FRAME_CAP;
    if (cap)
    {
        chrono::Millis left = 1000.0 / cap - (self.clock.timestamp() - now);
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
        bool? running = self.try_update();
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
    self.log.info("Warm reload: closing the app to open it again.");

    self.close();
    self.open(args, config);
}

// --- Private API ---

module magic::app @private;
import magic;

<*
 @param [&inout] app
 @param [in] sender
 @param [&in] evt
*>
fn bool forward_event(app::Application* app, void* sender, events::Event* evt)
{
    app.config.hooks.on_event(app, sender, evt);
    return false; // The program hears the event, and the other listeners get it too.
}

<*
 @param [&inout] assets
 @param path : "of an asset file or a meta file"
*>
fn void on_asset_file_changed(assets::Registry* assets, String path, platform::FileChange change)
{
    switch (change)
    {
        case ADDED: assets.register(path);
        case CHANGED: assets.reload(path);
        case REMOVED: assets.unregister(path);
    }
}

<*
 @param [&inout] app
 @param [in] sender
 @param [&in] evt
*>
fn bool on_request_exit(app::Application* app, void* sender, events::AppExitRequest* evt)
{
    app.state = EXITING;
    return true;
}

<*
 Does what the option `--bake` asks for.

 @param [&inout] self
 @return "false if an asset has a mistake"
*>
fn bool Application.bake_assets(&self) => @pool()
{
    String folder = self.dirs.asset_folder;
    if (!folder.len || !self.files.has_dir(folder))
    {
        self.log.error("There is no folder '%s' with assets to bake.", folder);
        return false;
    }
    assets::Baker baker = {
        .assets = &self.assets,
        .folder = folder,
        .cache = self.bake.cache ?: string::tformat("%s/bake", self.dirs.root),
        .version = self.bake.version,
    };
    return self.bake.list.len ? baker.list_changed(self.bake.list) : baker.bake_all();
}

<*
 Gives the title the frame rate of now, one time in each `RATE_PERIOD`. A release does not show the rate.

 @param [&inout] self
*>
fn void Application.refresh_title(&self, chrono::Millis now)
{
    if (self.headless || !build::IS_CHECKED || now < self.next_title) return;
    bool is_first = self.next_title == 0;
    self.next_title = now + chrono::RATE_PERIOD;
    if (is_first) return; // One frame has no rate.
    self.write_title();
    self.window.apply();
}
