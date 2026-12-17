<* Watching the frame rate. *>
module magic::app;
import magic;

<*
 Frame rate, averaged over a window rather than judged frame by frame: one
 long frame is a hitch, a slow window is worth a warning.
*>
struct FpsWatch
{
	Millis window;
	usz frames;
}

const Millis FPS_REPORT_INTERVAL = 30_000;

const double FPS_FLOOR = 30;

<* @param [&inout] self *>
fn void FpsWatch.watch(&self, Millis dt)
{
	self.frames++;
	self.window += dt;
	if (self.window < FPS_REPORT_INTERVAL) return;
	double rate = self.frames / (self.window / 1000.0);
	log::info("FPS: %.1f", rate);
	if (rate < FPS_FLOOR) log::warn("FPS dropped below %d: running at %.1f.", (int)FPS_FLOOR, rate);
	*self = {};
}
