<* A frame and its delta. *>
module magic::chrono;

<* The fixed step, which gives 60 fixed updates each second. *>
const chrono::Millis FIXED_DT = 1000.0 / 60.0;

<* The time of one frame. *>
struct Frame
{
    chrono::Millis dt;
    chrono::Millis last_poll; // 0 before the first frame, so that the first frame has a delta of 0.
    chrono::Millis accumulator;
}

<*
 Starts the frame at `now`, with the time since the last frame as its delta.

 @param [&inout] self
*>
fn void Frame.next(&self, chrono::Millis now)
{
    self.dt = self.last_poll > 0 ? now - self.last_poll : 0;
    self.last_poll = now;
    self.accumulator += self.dt;
}
