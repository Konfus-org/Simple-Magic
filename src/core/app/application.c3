<* The app: one instance of the engine, with its main loop and its lifecycle. *>
module magic::app;
import std::core::env, magic;

// --- Constants and faults ---

<* The build configuration in the title of the window. *>
const String BUILD_MODE = env::COMPILER_OPT_LEVEL == O0 ? "Debug" : "Optimized";

<* The app is in the ERROR state. *>
excuse FAILED;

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

    // Where the app is in its run.
    chrono::Frame frame;
    chrono::DrawRate draw_rate;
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
    platform::Input input;
    platform::Clock clock;
    platform::FileSystem files;
    platform::Libraries libraries;
    graphics::Renderer renderer;
    ecs::World world;
}

// --- Public API ---

<*
 Opens the app: log, events, the command line, assets, gems, window, renderer and then the program, in that order.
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
        .renderer = { .api = platform.renderer, .backend = platform.backend },
        .world = { .entities = platform.entities, .backend = platform.backend },
    };

    // The log starts before the runner reads the command line, but its file has the name and the folder from there.
    String[] name = cli::find_args(args, name_cmd::COMMAND, 1);
    String[] dirs = cli::find_args(args, dirs_cmd::COMMAND, 3);
    String root = dirs.len ? dirs[0] : self.dirs.root;
    // On the heap and not in the ledger, so that the log can report the leaks after all else is free.
    self.log.init(mem, &self.files, &self.clock, root, name.len ? name[0] : self.name);
    if (config.hooks && &config.hooks.on_open) config.hooks.on_open(self);
    self.memory.init(config.backing);
    self.events.init(self.memory.allocator(EVENT));
    self.events.listen(self, &on_request_exit, APP_REQUEST_EXIT);

    // Each line uses what the lines before it set.
    self.commands.init(self, args);
    self.apis.init(self);
    // Before the gems, which can register a loader and load an asset. The search for the assets thus uses the default
    // `FileSystem`, and a gem that replaces `FileSystem` must have the same files.
    self.assets.init(self.memory.allocator(ASSET), &self.files, &self.log, self.dirs.asset_folder);
    self.assets.register(assets::model_loader());
    self.assets.register(assets::material_loader());
    self.assets.register(assets::domain_loader());
    // Before the gems, which can register a component type.
    self.world.init(self.memory.allocator(ENTITY), &self.assets, &self.log);
    self.world.register(ecs::component_type{components::Transform}(&components::DEFAULT_TRANSFORM));
    self.world.register(ecs::component_type{components::Renderer}());
    self.world.register(ecs::component_type{components::Camera}(&components::DEFAULT_CAMERA));
    self.world.register(ecs::component_type{components::Light}(&components::DEFAULT_LIGHT));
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
        self.events.listen(self, &forward_event);
    }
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
    if (self.config.hooks && &self.config.hooks.on_exit)
    {
        self.config.hooks.on_exit(self);
    }

    // The renderer and the window run gem code, so they close before the gems unload.
    // The gems unload while the registries that they use are open.
    self.close_window();
    self.window_title.free(self.memory.allocator(APPLICATION));
    // The entities are in a gem.
    self.world.unload_all();
    self.gems.unload_all(self);
    self.world.free();
    self.assets.free();
    self.commands.free();
    self.apis.free();
    self.events.free();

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
    self.renderer.api.shutdown(&self.renderer);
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
    self.window_title = env::COMPILER_SAFE_MODE
        ? string::format(allocator, "%s | %s | %.0f FPS", self.name, BUILD_MODE, self.draw_rate.per_second)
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

    // The backend returns false to skip a frame, such as when the window is minimized.
    if (!self.headless && self.renderer.api.begin_frame(&self.renderer, &self.window))
    {
        self.renderer.api.draw_frame(&self.renderer, self.frame.dt);
        if (self.renderer.api.end_frame(&self.renderer)) self.draw_rate.add();
    }
    if (self.draw_rate.update(now) && env::COMPILER_SAFE_MODE && !self.headless)
    {
        self.write_title();
        self.window.apply();
    }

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
    // Last, so that a gem reloads between two frames.
    self.gems.update(self, now);

    if (self.frame_limit && --self.frame_limit == 0) self.state = EXITING;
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
 @param [&inout] app
 @param [in] sender
 @param [&in] evt
*>
fn bool on_request_exit(app::Application* app, void* sender, events::Event* evt)
{
    app.state = EXITING;
    return true;
}
