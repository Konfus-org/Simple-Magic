<* The option `--fps`: a report of the frame rate. *>
module magic::cli::frame_rate_cmd;
import magic;

const int DEFAULT_SECONDS @private = 30;

const double FPS_FLOOR @private = 30;

const commands::Command COMMAND = {
    .name = "fps",
    .short_name = "f",
    .help = @sprintf("Log the frame rate: --fps [seconds between reports, default %s]", DEFAULT_SECONDS),
    .is_startup = true,
    .run = &run,
};

<* The state of the frame rate report. *>
struct FrameRate
{
    // The report gives the mean rate of a window of time, because one long frame is not a slow app.
    bool is_on;
    chrono::Millis interval; // The length of one window.
    chrono::Millis window;
    usz frames;
}

<*
 Counts one frame, and logs the frame rate when the report is on and a window of time is complete.

 @param [&inout] self
 @param [&in] log
*>
fn void FrameRate.update(&self, debug::Log* log, chrono::Millis dt)
{
    if (!self.is_on) return;
    self.frames++;
    self.window += dt;
    if (self.window <= 0 || self.window < self.interval) return;
    double rate = self.frames / (self.window / 1000.0);
    log.info("FPS: %.1f", rate);
    if (rate < FPS_FLOOR) log.warn("FPS dropped below %d: running at %.1f.", (int)FPS_FLOOR, rate);
    self.frames = 0;
    self.window = 0;
}

module magic::cli::frame_rate_cmd @private;
import magic;

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the arguments that came after the option"
*>
fn void run(void* context, app::Application* app, String[] args)
{
    double seconds = args.len ? args[0].to_double() ?? -1.0 : DEFAULT_SECONDS;
    if (seconds < 0)
    {
        app.log.warn("--fps: '%s' is not a number of seconds", args[0]);
        return;
    }
    app.frame_rate = { .is_on = true, .interval = seconds * 1000 };
}
