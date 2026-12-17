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

fn Millis timestamp_ms() => platform::get_timestamp();
fn Millis timestamp_ns() => timestamp_ms() * 1_000_000;
fn Millis timestamp_s() => timestamp_ms() / 1000;
fn DateTime now() => platform::get_datetime();

<*
 Milliseconds since `last_poll`, which is moved up to now.

 @param [&inout] last_poll
*>
fn Millis calculate_dt(Millis* last_poll)
{
	Millis time = timestamp_ms();
	Millis delta = *last_poll > 0 ? time - *last_poll : 0;
	*last_poll = time;
	return delta;
}

<* @param [&inout] self *>
fn void Frame.next(&self)
{
	self.dt = calculate_dt(&self.last_poll);
	self.accumulator += self.dt;
}
