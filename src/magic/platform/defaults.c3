<* The standard library behind the platform defaults: time and files with no platform gem. *>
module magic::platform @private;
import std::io, std::time, std::thread, libc, magic;

Clock started;

fn void std_sleep(Millis ms)
{
	if (ms > 0) (void)thread::sleep(time::us((long)(ms * 1000)));
}

fn Millis std_timestamp()
{
	if (!started) started = std::time::clock::now();
	return (Millis)started.to_now() / 1_000_000.0;
}

fn chrono::DateTime std_datetime()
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

fn bool std_copy_file(String from, String to) => @pool()
{
	char[]? data = file::load_temp(from);
	if (catch data) return false;
	return @ok(file::save(to, data));
}

fn bool std_delete_file(String path) => @ok(file::delete(path));

fn bool std_move_file(String from, String to) => @pool()
{
	return libc::rename(from.zstr_tcopy(), to.zstr_tcopy()) == 0;
}

<* The standard library only has whole seconds: microseconds, scaled to nanoseconds. *>
fn long std_modified_time(String path)
{
	Time? modified = file::last_modified(path);
	if (catch modified) return 0;
	return (long)modified * 1000;
}

fn String[] std_read_dir(Allocator allocator, String dir, bool recursive) => @pool()
{
	PathList? found = path::ls(tmem, path::tnew(dir) ?? (Path)dir, recursive: recursive);
	if (catch found) return {};
	String[] names = alloc::new_array(allocator, String, found.len());
	foreach (i, p : found) names[i] = ((String)p).copy(allocator);
	return names;
}
