<* The rate of the frames that a person sees. *>
module magic::chrono;

// --- Constants and faults ---

<* The time between two values, so that a person can read them. *>
const chrono::Millis RATE_PERIOD = 1000;

// --- Types ---

<*
 Counts the frames that the renderer drew. `Frame.rate` is higher when the app runs faster than the GPU, because the
 renderer then skips frames.
*>
struct DrawRate
{
    double per_second; // The rate of the last full period. 0 before its end.
    chrono::Millis period_start; // 0 before the first update.
    uint frames; // The frames of this period.
}

// --- Public API ---

<*
 Counts one drawn frame.

 @param [&inout] self
*>
fn void DrawRate.add(&self) => self.frames++;

<*
 Call it in each frame, also in one that was not drawn, so that the rate goes to 0 when nothing is drawn.

 @param [&inout] self
 @return "true if `per_second` has a new value"
*>
fn bool DrawRate.update(&self, chrono::Millis now)
{
    if (self.period_start == 0)
    {
        *self = { .period_start = now }; // The frame that starts a period is not in it.
        return false;
    }
    chrono::Millis period = now - self.period_start;
    if (period < RATE_PERIOD) return false;
    *self = { .per_second = self.frames * 1000.0 / period, .period_start = now };
    return true;
}
