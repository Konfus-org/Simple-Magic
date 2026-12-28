<* The clock of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import magic;

const ClockApi CLOCK_DEFAULTS = {
    .sleep = &std_sleep,
    .timestamp = &std_timestamp,
    .datetime = &std_datetime,
};

<* @param [&inout] clock *>
alias SleepFn = fn void(Clock* clock, Millis ms);

<* @param [&inout] clock *>
alias TimestampFn = fn Millis(Clock* clock);

<* @param [&inout] clock *>
alias DateTimeFn = fn DateTime(Clock* clock);

<* The functions of a clock. *>
struct ClockApi
{
    SleepFn sleep;
    TimestampFn timestamp;
    DateTimeFn datetime;
}

<* The clock and the calendar. *>
struct Clock
{
    ClockApi api;
    void* backend; // The data of the implementation.
}

<* @param [&inout] self *>
fn void Clock.sleep(&self, Millis ms) => self.api.sleep(self, ms);

<* @param [&inout] self *>
fn Millis Clock.timestamp(&self) => self.api.timestamp(self);

<* @param [&inout] self *>
fn DateTime Clock.datetime(&self) => self.api.datetime(self);

module magic::platform @private;
import std::time, std::thread, magic;

<* @param [&in] clock *>
fn void std_sleep(Clock* clock, Millis ms)
{
    if (ms > 0) (void)thread::sleep(time::us((long)(ms * 1000)));
}

<* @param [&in] clock *>
fn Millis std_timestamp(Clock* clock) => (Millis)std::time::clock::now() / 1_000_000.0;

<* @param [&in] clock *>
fn chrono::DateTime std_datetime(Clock* clock)
{
    std::time::DateTime now = datetime::now();
    return {
        .year = now.year,
        .month = (char)now.month.ordinal + 1,
        .day = (char)now.day,
        .hour = (char)now.hour,
        .minute = (char)now.min,
        .second = (char)now.sec,
        .millisecond = (ushort)(now.usec / 1000),
    };
}
