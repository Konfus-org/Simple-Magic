<* The frame rate report that `--fps` starts. *>
module magic::cli;
import magic;

const double FPS_FLOOR @private = 30;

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
