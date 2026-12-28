<* The clock and the calendar through SDL. *>
module sdl_platform;
import magic, sdl3;

module sdl_platform @private;
import magic, sdl3;

<* @param [&in] clock *>
fn void sleep(platform::Clock* clock, chrono::Millis ms)
{
    if (ms > 0) sdl3::delay_ns((ulong)(ms * 1e6));
}

<* @param [&in] clock *>
fn chrono::Millis timestamp(platform::Clock* clock) => sdl3::get_ticks_ns() / 1e6;

<* @param [&in] clock *>
fn chrono::DateTime datetime(platform::Clock* clock)
{
    sdl3::Time time;
    sdl3::DateTime date;
    if (!sdl3::get_current_time(&time) || !sdl3::time_to_date_time(time, &date, true)) return {};
    return {
        .year = date.year,
        .month = (char)date.month,
        .day = (char)date.day,
        .hour = (char)date.hour,
        .minute = (char)date.minute,
        .second = (char)date.second,
        .millisecond = (ushort)(date.nanosecond / 1_000_000),
    };
}
