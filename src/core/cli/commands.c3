<* The commands that each app reads from its command line. *>
module magic::cli;
import std::collections::list, magic;

const int FPS_DEFAULT_SECONDS @private = 30;

<*
 The options of the engine. `run_option` runs each one, but not `help`, at once when the app opens.
 A gem cannot register a command with one of their names.
*>
const commands::Command[] CORE @private = {
    HELP,
    { .name = "name", .short_name = "n", .help = "Define name of application: --name <name>" },
    {
        .name = "window", .short_name = "w",
        .help = "Define window properties: --window <width> <height> <windowed|fullscreen>"
    },
    { .name = "dirs", .short_name = "d", .help = "Define directories: --dirs <root> <gems> <assets>" },
    {
        .name = "fps", .short_name = "f",
        .help = @sprintf("Log the frame rate: --fps [seconds between reports, default %s]", FPS_DEFAULT_SECONDS)
    },
    { .name = "frame-cap", .help = "Hold the loop to a frame rate: --frame-cap <frames per second>" },
    {
        .name = "render-backend",
        .help = "Choose what the renderer draws with: --render-backend <vulkan|d3d12|metal|...>"
    },
    { .name = "headless", .help = "Run with no window and no renderer" },
    { .name = "frames", .help = "Exit after a number of frames: --frames <count>" },
};

const commands::Command HELP @private = { .name = "help", .short_name = "h", .help = "Get info on available options" };

<* A run of a command that waits for the next update. *>
struct Request @private
{
    String name; // Owned.
    String[] args; // Owned, and each string in it.
}

<* The commands of the command line, the runs that wait, and the state that the commands start. *>
struct Commands
{
    cli::FrameRate frame_rate; // `--fps` starts it.
    commands::Registry registry; // The commands of the gems and the program.
    List{cli::Request} pending; // In the order of the calls of `queue`.
    Allocator allocator; // Gives the copies that `pending` holds.
}

<*
 @param [&inout] self
 @param [&in] log : "gets a warning for a registration that is refused"
*>
fn void Commands.init(&self, Allocator allocator, debug::Log* log)
{
    self.allocator = allocator;
    self.registry.init(allocator, log);
    self.pending.init(allocator, 0);
}

<*
 Frees the commands, and each run that waits.

 @param [&inout] self
*>
fn void Commands.free(&self)
{
    foreach (request : self.pending) free_request(request, self.allocator);
    self.pending.free();
    self.registry.free();
}

<*
 Reads the command line `argv`. An option of the engine runs at once, because it sets how the app opens.
 Each other option goes into the queue, because the gems that have their commands load later.

 @param [&inout] self
 @param [&inout] app : "the options change it"
 @param [in] argv : "the first entry is the program, which is not an option"
*>
fn void Commands.run(&self, app::Application* app, String[] argv)
{
    @each_option(argv; String name, String[] args)
    {
        if (is_core(name) && !HELP.is_named(name))
        {
            run_option(self, app, name, args);
        }
        else
        {
            self.queue(name, args);
        }
    };
}

<*
 Registers `command`. It runs nothing: `queue` asks for a run, and `update` does it.

 @param [&inout] self
 @return "true if the command is registered"
 @require command.name.len > 0 : "a command has a name"
 @require command.run != null
*>
fn bool Commands.register(&self, commands::Command command)
{
    if (is_core(command.name) || is_core(command.short_name))
    {
        self.registry.log.warn(
            "Command '%s' is not registered: an option of the engine has one of its names.",
            command.name
        );
        return false;
    }
    return self.registry.register(command);
}

<*
 Removes the command with the name `name`.

 @param [&inout] self
*>
fn void Commands.unregister(&self, String name) => self.registry.unregister(name);

<*
 Asks for one run of the command with the name `name`. The run occurs at the next `update`, so a caller can
 ask at any time, and the command always runs at the same place in the frame.

 @param [&inout] self
 @param [in] args : "the arguments of the run, which the queue copies"
 @require name.len > 0
*>
fn void Commands.queue(&self, String name, String[] args)
{
    String[] copy = alloc::new_array(self.allocator, String, args.len);
    foreach (i, arg : args) copy[i] = arg.copy(self.allocator);
    self.pending.push({ name.copy(self.allocator), copy });
}

<*
 Runs each command that waits in the queue, in order. Warns about a name that no command has.
 The app calls it after the gems load, and at the end of each frame.

 @param [&inout] self
 @param [&inout] app : "each command gets it"
*>
fn void Commands.update(&self, app::Application* app)
{
    // A command that queues a command adds to the end. That run waits for the next update, so a frame cannot hang.
    for (sz left = self.pending.len(); left > 0; left--)
    {
        cli::Request request = self.pending[0];
        self.pending.remove_at(0);
        defer free_request(request, self.allocator);

        if (HELP.is_named(request.name))
        {
            foreach (command : CORE) log_help(&app.log, command);
            foreach (command : self.registry.commands) log_help(&app.log, command);
            continue;
        }
        if (!self.registry.run(app, request.name, request.args)) app.log.warn("unknown option: %s", request.name);
    }
}

module magic::cli @private;
import magic;

fn bool is_option(String arg) => arg.len > 1 && arg[0] == '-';

<* Says if an option of the engine has `name` as its name or its short name. *>
fn bool is_core(String name)
{
    foreach (command : CORE)
    {
        if (command.is_named(name)) return true;
    }
    return false;
}

<* Frees the copies that `queue` made. *>
fn void free_request(cli::Request request, Allocator allocator)
{
    foreach (arg : request.args) arg.free(allocator);
    alloc::free(allocator, request.args.ptr);
    request.name.free(allocator);
}

<* @param [&in] log *>
fn void log_help(debug::Log* log, commands::Command command)
{
    if (command.short_name.len)
    {
        log.info("%s, %s, %s", command.short_name, command.name, command.help);
        return;
    }
    log.info("%s, %s", command.name, command.help);
}

<*
 Runs the body for each option of the command line `argv`, with the name of the option and its arguments.

 @param [in] argv : "the first entry is the program, which is not an option"
*>
macro @each_option(String[] argv; @body(String name, String[] args))
{
    // An option takes the arguments up to the next option. The first argument that is not an option ends the line.
    for (usz i = 1; i < argv.len && is_option(argv[i]);)
    {
        String name = argv[i][1] == '-' ? argv[i][2..] : argv[i][1..];
        usz first = ++i;
        while (i < argv.len && !is_option(argv[i])) i++;
        @body(name, argv[first:i - first]);
    }
}

<*
 @param [&inout] self
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run_option(cli::Commands* self, app::Application* app, String name, String[] args)
{
    switch (name)
    {
        case "n":
        case "name":
            if (args.len < 1)
            {
                app.log.warn("--name needs a value");
                return;
            }
            app.name = args[0];
            app.window.title = app.name;
        case "w":
        case "window":
            if (args.len < 3)
            {
                app.log.warn("--window needs 3 values");
                return;
            }
            platform::WindowMode? mode = @named(platform::WindowMode, args[2]);
            if (catch mode)
            {
                app.log.warn("--window: '%s' is not a window mode (windowed or fullscreen)", args[2]);
                return;
            }
            app.window.size = { args[0].to_uint() ?? 0, args[1].to_uint() ?? 0 };
            app.window.mode = mode;
        case "d":
        case "dirs":
            if (args.len < 3)
            {
                app.log.warn("--dirs needs 3 values");
                return;
            }
            app.dirs = { args[0], args[1], args[2] };
        case "f":
        case "fps":
            double seconds = args.len ? args[0].to_double() ?? -1.0 : FPS_DEFAULT_SECONDS;
            if (seconds < 0)
            {
                app.log.warn("--fps: '%s' is not a number of seconds", args[0]);
                return;
            }
            self.frame_rate = { .is_on = true, .interval = seconds * 1000 };
        case "frame-cap":
            uint? cap = args.len ? args[0].to_uint() : NOT_FOUND~;
            if (catch cap)
            {
                app.log.warn("--frame-cap needs a number of frames per second");
                return;
            }
            app.frame_cap = cap;
        case "render-backend":
            graphics::Backend? backend = args.len ? @named(graphics::Backend, args[0]) : NOT_FOUND~;
            if (catch backend)
            {
                app.log.warn("--render-backend needs a render backend (vulkan, d3d12, metal, ...)");
                return;
            }
            app.render_backend = backend;
        case "headless":
            app.headless = true;
        case "frames":
            ulong? count = args.len ? args[0].to_ulong() : NOT_FOUND~;
            if (catch count)
            {
                app.log.warn("--frames needs a number of frames");
                return;
            }
            app.frame_limit = count;
    }
}

<*
 Gives the value of the enum `$Type` that has the name `name`, in upper case or lower case.

 @return? NOT_FOUND : "no value has that name"
*>
macro @named($Type, String name)
{
    foreach (i, value_name : $Type::names)
    {
        if (!name.compare_to_ignore_case(value_name)) return $Type::from_ordinal(i);
    }
    return NOT_FOUND~;
}
