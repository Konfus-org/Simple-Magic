<*
 The platform: a window, its events and input, time and files.

 What the platform can do is a table of function pointers, `PlatformApi`.
 A platform gem fills in the entries it implements; the rest keep their
 defaults. The window entries default to doing nothing (no window, so the app
 stops on its first pump), but time and files default to the C3 standard
 library, so the engine can sleep, tell the time and read files with no gem
 at all.

 Slots are named by reflection (`PlatformApi.setup`, ...), so there is no
 per-slot registration macro: see `gems::register_api` and `gems::@fills`.
*>
module magic::platform;
import std::io, std::collections::list;
import magic, magic::input, magic::events, magic::chrono;

struct WindowState
{
	String title;
	Size size;
	char mode; // 0 windowed, anything else fullscreen
}

struct PlatformState
{
	String name;
	WindowState window;
	InputState input;
	void* native_window; // The platform's own window handle, for a render backend to draw on.
}

<* @param [&inout] state *>
alias SetupFn = fn bool(PlatformState* state);
alias CleanupFn = fn void();
<* @param [&out] out *>
alias PollEventFn = fn bool(Event* out);
<* @param [&out] state : "the platform's window and input, as of now" *>
alias PumpFn = fn bool(PlatformState* state);
<* @param [&in] state : "the window as the app wants it" *>
alias UpdateFn = fn bool(PlatformState* state);
alias SleepFn = fn void(Millis ms);
alias TimestampFn = fn Millis();
alias DateTimeFn = fn DateTime();
alias TwoPathFn = fn bool(String from, String to);
alias PathFn = fn bool(String path);
alias ReadDirFn = fn String[](Allocator allocator, String path, bool recursive);
<* @return? io::FILE_NOT_FOUND, file::load! : "the file did not read" *>
alias ReadFileFn = fn char[]?(Allocator allocator, String path);

struct PlatformApi
{
	SetupFn setup;
	CleanupFn cleanup;
	PollEventFn poll_event;
	PumpFn pump;
	UpdateFn update;
	SleepFn sleep;
	TimestampFn get_timestamp;
	DateTimeFn get_datetime;
	TwoPathFn copy_file;
	PathFn delete_file;
	TwoPathFn move_file;
	PathFn file_exists;
	PathFn dir_exists;
	ReadDirFn read_dir;
	ReadFileFn read_file;
}

const PlatformApi DEFAULTS = {
	.setup = fn (state) => false,
	.cleanup = fn () {},
	.poll_event = fn (out) => false,
	.pump = fn (state) => false,
	.update = fn (state) => false,
	.sleep = &std_sleep,
	.get_timestamp = &std_timestamp,
	.get_datetime = &std_datetime,
	.copy_file = &std_copy_file,
	.delete_file = &std_delete_file,
	.move_file = &std_move_file,
	.file_exists = fn (p) => file::is_file(p),
	.dir_exists = fn (p) => file::is_dir(p),
	.read_dir = &std_read_dir,
	.read_file = fn (allocator, p) => file::load(allocator, p),
};

PlatformApi own_api @private = DEFAULTS;
PlatformApi* api @private = &own_api;

<* The slot table in use. A gem's copy of this module is pointed at the host's. *>
fn PlatformApi* current() => api;
<* @param [inout] table : "null for this image's own" *>
fn void use(PlatformApi* table) => api = table ?: &own_api;

<* @param [&inout] state *>
fn bool setup(PlatformState* state) => api.setup(state);
fn void cleanup() => api.cleanup();
<* @param [&out] out *>
fn bool poll_event(Event* out) => api.poll_event(out);
<* @param [&out] state *>
fn bool pump(PlatformState* state) => api.pump(state);
<* @param [&in] state *>
fn bool update(PlatformState* state) => api.update(state);
fn void sleep(Millis ms) => api.sleep(ms);
fn Millis get_timestamp() => api.get_timestamp();
fn DateTime get_datetime() => api.get_datetime();
fn bool copy_file(String from, String to) => api.copy_file(from, to);
fn bool delete_file(String path) => api.delete_file(path);
fn bool move_file(String from, String to) => api.move_file(from, to);
fn bool file_exists(String path) => api.file_exists(path);
fn bool dir_exists(String path) => api.dir_exists(path);
fn String[] read_dir(Allocator allocator, String path, bool recursive = false) => api.read_dir(allocator, path, recursive);
<* @return? io::FILE_NOT_FOUND, file::load! : "the file did not read" *>
fn char[]? read_file(Allocator allocator, String path) => api.read_file(allocator, path);

module magic::platform @private;
import std::io, std::io::path, std::time, std::thread, std::collections::list, libc;
import magic;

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
		.milliseconds = now.usec / 1000.0,
		.seconds = now.sec,
		.day = now.day,
		.month = (Millis)now.month.ordinal + 1,
		.year = now.year,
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

fn String[] std_read_dir(Allocator allocator, String dir, bool recursive) => @pool()
{
	PathList? found = path::ls(tmem, path::tnew(dir) ?? (Path)dir, recursive: recursive);
	if (catch found) return {};
	String[] names = alloc::new_array(allocator, String, found.len());
	foreach (i, p : found) names[i] = ((String)p).copy(allocator);
	return names;
}
