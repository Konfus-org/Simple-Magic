<* A frame and its delta. *>
module magic::chrono;

// --- Constants and faults ---

<* The fixed step, which gives 60 fixed updates each second. *>
const chrono::Millis FIXED_DT = 1000.0 / 60.0;

<* The most time that waits for the fixed steps. More steps would make the next frame long too. *>
const chrono::Millis MAX_CATCH_UP = 250;

<* The weight of the newest frame in the mean, so that one long frame does not look like a slow app. *>
const double MEAN_WEIGHT @private = 0.05;

// --- Types ---

<* The time of one frame. *>
struct Frame
{
    chrono::Millis dt;
    chrono::Millis mean_dt; // The smoothed delta. 0 before the second frame.
    chrono::Millis last_poll; // 0 before the first frame, so that the first frame has a delta of 0.
    chrono::Millis accumulator;
}

// --- Methods and internal helpers ---

<*
 Starts the frame at `now`, with the time since the last frame as its delta.

 @param [&inout] self
*>
fn void Frame.next(&self, chrono::Millis now)
{
    self.dt = self.last_poll > 0 ? now - self.last_poll : 0;
    self.mean_dt = self.mean_dt > 0 ? self.mean_dt + (self.dt - self.mean_dt) * MEAN_WEIGHT : self.dt;
    self.last_poll = now;
    self.accumulator = min(self.accumulator + self.dt, MAX_CATCH_UP);
}

<*
 Gives the smoothed number of frames in one second, or 0 before the second frame.

 @param [&in] self
*>
fn double Frame.rate(&self) => self.mean_dt > 0 ? 1000.0 / self.mean_dt : 0;
