<* The clock of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import magic;

// --- Constants and faults ---

const platform::ClockApi CLOCK_DEFAULTS = {
    .sleep = &std_sleep,
    .timestamp = &std_timestamp,
    .datetime = &std_datetime,
};

// --- Types ---

<* The functions of a clock. *>
struct ClockApi
{
    platform::SleepFn sleep;
    platform::TimestampFn timestamp;
    platform::DateTimeFn datetime;
}

<* The clock and the calendar. *>
struct Clock
{
    platform::ClockApi api;
    void* backend; // The data of the implementation.
}

<* @param [&inout] clock *>
alias SleepFn = fn void(platform::Clock* clock, chrono::Millis ms);

<* @param [&inout] clock *>
alias TimestampFn = fn chrono::Millis(platform::Clock* clock);

<* @param [&inout] clock *>
alias DateTimeFn = fn chrono::DateTime(platform::Clock* clock);

// --- Public API ---

<* @param [&inout] self *>
fn void Clock.sleep(&self, chrono::Millis ms) => self.api.sleep(self, ms);

<* @param [&inout] self *>
fn chrono::Millis Clock.timestamp(&self) => self.api.timestamp(self);

<* @param [&inout] self *>
fn chrono::DateTime Clock.datetime(&self) => self.api.datetime(self);

// --- Private API ---

module magic::platform @private;
import std::thread, std::time, magic;

<* @param [&in] clock *>
fn void std_sleep(platform::Clock* clock, chrono::Millis ms)
{
    if (ms > 0) (void)thread::sleep(time::us((long)(ms * 1000)));
}

<* @param [&in] clock *>
fn chrono::Millis std_timestamp(platform::Clock* clock) => (chrono::Millis)std::time::clock::now() / 1_000_000.0;

<* @param [&in] clock *>
fn chrono::DateTime std_datetime(platform::Clock* clock)
{
    std::time::TzDateTime now = datetime::now().to_local();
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
