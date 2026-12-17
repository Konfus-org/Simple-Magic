<* Time: timestamps from the platform, frames and their deltas. *>
module magic::chrono;
import magic, magic::platform;

<* The fixed step, in milliseconds: physics runs at exactly 60 Hz. *>
const Millis FIXED_DT = 1000.0 / 60.0;

struct DateTime
{
	Millis milliseconds;
	Millis seconds;
	Millis day;
	Millis month;
	Millis year;
}

<*
 Zero-initialize it: a zero last_poll means never polled, so the first frame
 has a zero delta rather than the whole time since the platform started.
*>
struct Frame
{
	Millis dt;
	Millis last_poll;
	Millis accumulator;
}

<*
 Start the frame at `now`: its delta is the time since the last one.

 @param [&inout] self
*>
fn void Frame.next(&self, Millis now)
{
	self.dt = self.last_poll > 0 ? now - self.last_poll : 0;
	self.last_poll = now;
	self.accumulator += self.dt;
}
