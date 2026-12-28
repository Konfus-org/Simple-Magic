<* The clock and the calendar through SDL. *>
module sdl_platform;
import magic, sdl3;

module sdl_platform @private;
import magic, sdl3;

<* @param [&in] platform *>
fn void sleep(Platform* platform, Millis ms)
{
    if (ms > 0) sdl3::delay_ns((ulong)(ms * 1e6));
}

<* @param [&in] platform *>
fn Millis timestamp(Platform* platform) => sdl3::get_ticks_ns() / 1e6;

<* @param [&in] platform *>
fn chrono::DateTime datetime(Platform* platform)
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
