<* A frame and its delta. *>
module magic::chrono;

// --- Constants and faults ---

<* The fixed step, which gives 60 fixed updates each second. *>
const chrono::Millis FIXED_DT = 1000.0 / 60.0;

<* The most time that waits for the fixed steps. More steps would make the next frame long too. *>
const chrono::Millis MAX_CATCH_UP = 250;

<* The time that a frame rate is for, so that a person can read it before the next one. *>
const chrono::Millis RATE_PERIOD = 1000;

// --- Types ---

<* The time of one frame. *>
struct Frame
{
    chrono::Millis dt;
    chrono::Millis last_poll; // 0 before the first frame, so that the first frame has a delta of 0.
    chrono::Millis accumulator;
    chrono::Millis period_start;
    uint period_frames; // The frames since `period_start`.
    double period_rate; // The rate of the last full period. 0 before its end.
}

// --- Public API ---

<*
 Starts the frame at `now`, with the time since the last frame as its delta.

 @param [&inout] self
*>
fn void Frame.next(&self, chrono::Millis now)
{
    self.dt = self.last_poll > 0 ? now - self.last_poll : 0;
    self.count(now);
    self.last_poll = now;
    self.accumulator = min(self.accumulator + self.dt, MAX_CATCH_UP);
}

<*
 Gives the number of frames in one second, from the last full `RATE_PERIOD`. In the first period it is the rate up to
 now, and 0 before the second frame.

 @param [&in] self
*>
fn double Frame.rate(&self)
{
    if (self.period_rate > 0) return self.period_rate;
    chrono::Millis elapsed = self.last_poll - self.period_start;
    return elapsed > 0 ? self.period_frames * 1000.0 / elapsed : 0;
}

// --- Private API ---

module magic::chrono @private;

<*
 Counts the frame that starts at `now`. A mean of the deltas would show one long frame for seconds.

 @param [&inout] self
*>
fn void Frame.count(&self, chrono::Millis now)
{
    if (self.period_start == 0)
    {
        self.period_start = now; // The frame that starts a period is not in it.
        return;
    }
    self.period_frames++;
    chrono::Millis period = now - self.period_start;
    if (period < RATE_PERIOD) return;
    self.period_rate = self.period_frames * 1000.0 / period;
    self.period_start = now;
    self.period_frames = 0;
}
