module sdl_platform;
import magic, sdl3;

fn void sleep(Millis ms)
{
	if (ms > 0) sdl3::delay_ns((ulong)(ms * 1e6));
}

fn Millis get_timestamp() => sdl3::get_ticks_ns() / 1e6;

fn magic::chrono::DateTime get_datetime()
{
	sdl3::Time time;
	sdl3::DateTime date;
	if (!sdl3::get_current_time(&time) || !sdl3::time_to_date_time(time, &date, true)) return {};
	return {
		.milliseconds = date.nanosecond / 1e6,
		.seconds = date.second,
		.day = date.day,
		.month = date.month,
		.year = date.year,
	};
}
