<*
 The command line: the options every app understands, read once as the app
 opens, before its gems load.

   --help                                               list the options
   --name <name>                                        name the app
   --window <width> <height> <windowed|fullscreen>      size the window
   --dirs <root> <gems> <assets>                        say where things are
   --fps [seconds]                                      log the frame rate
   --frame-cap <frames per second>                      hold the loop to a frame rate
   --render-backend <vulkan|d3d12|metal|...>            choose what the renderer draws with
   --headless                                           run with no window and no renderer
   --frames <count>                                     exit after that many frames

 The first five also go by their first letter (-h, -n, -w, -d, -f). An option takes the
 arguments up to the next one, and the first argument that is not an option
 ends the line. The app owns a `Cli`: `app.cli`.
*>
module magic::cli;
import magic;

const double FPS_DEFAULT_SECONDS @private = 30;

const double FPS_FLOOR @private = 30;

<*
 What the command line asked for that lasts past the reading of it: the frame
 rate report. The rate is averaged over a window rather than judged frame by
 frame: one long frame is a hitch, a slow window is worth a warning.
*>
struct Cli
{
    bool fps_on;         // Set by --fps.
    Millis fps_interval; // How long a window is.
    Millis fps_window;
    usz fps_frames;
}

<*
 Run every option on the command line `argv`, in order. argv[0], the program,
 is skipped; an option this module does not know is warned about and skipped.

 @param [&inout] self
 @param [&inout] app : "what the options are applied to"
 @param [in] argv
*>
fn void Cli.run(&self, App* app, String[] argv)
{
    for (usz i = 1; i < argv.len && is_option(argv[i]);)
    {
        String name = argv[i][1] == '-' ? argv[i][2..] : argv[i][1..];
        usz first = ++i;
        while (i < argv.len && !is_option(argv[i])) i++;
        run_option(self, app, name, argv[first:i - first]);
    }
}

<*
 Once a frame: count it, and report the rate if --fps asked and a window has passed.

 @param [&inout] self
 @param [&in] log
*>
fn void Cli.update(&self, Log* log, Millis dt)
{
    if (!self.fps_on) return;
    self.fps_frames++;
    self.fps_window += dt;
    if (self.fps_window <= 0 || self.fps_window < self.fps_interval) return;
    double rate = self.fps_frames / (self.fps_window / 1000.0);
    log.info("FPS: %.1f", rate);
    if (rate < FPS_FLOOR) log.warn("FPS dropped below %d: running at %.1f.", (int)FPS_FLOOR, rate);
    self.fps_frames = 0;
    self.fps_window = 0;
}

module magic::cli @private;
import magic;

fn bool is_option(String arg) => arg.len > 1 && arg[0] == '-';

<*
 @param [&inout] self
 @param [&inout] app
 @param [in] args : "the arguments that followed the option"
*>
fn void run_option(Cli* self, App* app, String name, String[] args)
{
    switch (name)
    {
        case "h":
        case "help":
            app.log.info("h, help, Get info on available options");
            app.log.info("n, name, Define name of application: --name <name>");
            app.log.info("w, window, Define window properties: --window <width> <height> <windowed|fullscreen>");
            app.log.info("d, dirs, Define directories: --dirs <root> <gems> <assets>");
            app.log.info("f, fps, Log the frame rate: --fps [seconds between reports, default %d]",
                (int)FPS_DEFAULT_SECONDS);
            app.log.info("frame-cap, Hold the loop to a frame rate: --frame-cap <frames per second>");
            app.log.info(
                "render-backend, Choose what the renderer draws with: --render-backend <vulkan|d3d12|metal|...>");
            app.log.info("headless, Run with no window and no renderer");
            app.log.info("frames, Exit after a number of frames: --frames <count>");
        case "n":
        case "name":
            if (args.len < 1)
            {
                app.log.warn("--name needs a value");
                return;
            }
            app.name = args[0];
            app.platform.state.name = app.name;
        case "w":
        case "window":
            if (args.len < 3)
            {
                app.log.warn("--window needs 3 values");
                return;
            }
            WindowMode? mode = @named(WindowMode, args[2]);
            if (catch mode)
            {
                app.log.warn("--window: '%s' is not a window mode (windowed or fullscreen)", args[2]);
                return;
            }
            app.platform.state.window.size = { args[0].to_uint() ?? 0, args[1].to_uint() ?? 0 };
            app.platform.state.window.mode = mode;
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
            self.fps_on = true;
            self.fps_interval = seconds * 1000;
        case "frame-cap":
            uint? cap = args.len ? args[0].to_uint() : NOT_FOUND~;
            if (catch cap)
            {
                app.log.warn("--frame-cap needs a number of frames per second");
                return;
            }
            app.frame_cap = cap;
        case "render-backend":
            Backend? backend = args.len ? @named(Backend, args[0]) : NOT_FOUND~;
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
        default:
            app.log.warn("unknown option: %s", name);
    }
}

<*
 The value of the enum `$Type` called `name`, in any letter case.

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
