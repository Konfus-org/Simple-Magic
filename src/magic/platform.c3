<*
 The platform: a window, its events and input, time and files.

 What the platform can do is a table of function pointers, `Api`.
 A platform gem fills in the entries it implements; the rest keep their
 defaults. The window entries default to doing nothing (no window, so the app
 stops on its first pump), but time and files default to the C3 standard
 library, so the engine can sleep, tell the time and read files with no gem
 at all.

 The app owns a `Platform`: the table and the state it works on, with a
 method for everything the table can do (and the file helpers built on it).
 Slots are named by reflection (`magic::platform::Api.setup`, ...): see
 `SlotRegistry.register_api` and `gems::@fills`.
*>
module magic::platform;
import std::io, std::io::path, std::collections::list;
import magic, magic::input, magic::events, magic::chrono;

<* How the window takes the screen. *>
enum WindowMode : char
{
	WINDOWED,
	FULLSCREEN,
}

<*
 The mode called `name`, in any letter case: `fullscreen` on the command line.

 @param [in] name
 @return? NOT_FOUND : "no mode has that name"
*>
fn WindowMode? window_mode_named(String name)
{
	foreach (i, mode_name : WindowMode::names)
	{
		if (!name.compare_to_ignore_case(mode_name)) return WindowMode::from_ordinal(i);
	}
	return NOT_FOUND~;
}

struct Window
{
	String title;
	Size size;
	WindowMode mode;
}

struct State
{
	String name;
	Window window;
	input::State input;
	void* native_window; // The platform's own window handle, for a render backend to draw on.
}

<* @param [&inout] state *>
alias SetupFn = fn bool(State* state);
alias CleanupFn = fn void();
<* @param [&out] out *>
alias PollEventFn = fn bool(Event* out);
<* @param [&out] state : "the platform's window and input, as of now" *>
alias PumpFn = fn bool(State* state);
<* @param [&in] state : "the window as the app wants it" *>
alias UpdateFn = fn bool(State* state);
alias SleepFn = fn void(Millis ms);
alias TimestampFn = fn Millis();
alias DateTimeFn = fn DateTime();
alias TwoPathFn = fn bool(String from, String to);
alias PathFn = fn bool(String path);
<* A stamp that changes whenever the file does, in nanoseconds; 0 if there is no such file. *>
alias ModifiedTimeFn = fn long(String path);
alias ReadDirFn = fn String[](Allocator allocator, String path, bool recursive);
<* @return? io::FILE_NOT_FOUND, file::load! : "the file did not read" *>
alias ReadFileFn = fn char[]?(Allocator allocator, String path);

struct Api
{
	SetupFn setup;
	CleanupFn cleanup;
	PollEventFn poll_event;
	PumpFn pump;
	UpdateFn update;
	SleepFn sleep;
	TimestampFn timestamp;
	DateTimeFn datetime;
	TwoPathFn copy_file;
	PathFn delete_file;
	TwoPathFn move_file;
	PathFn file_exists;
	PathFn dir_exists;
	ModifiedTimeFn modified_time;
	ReadDirFn read_dir;
	ReadFileFn read_file;
}

const Api DEFAULTS = {
	.setup = fn (state) => false,
	.cleanup = fn () {},
	.poll_event = fn (out) => false,
	.pump = fn (state) => false,
	.update = fn (state) => false,
	.sleep = &std_sleep,
	.timestamp = &std_timestamp,
	.datetime = &std_datetime,
	.copy_file = &std_copy_file,
	.delete_file = &std_delete_file,
	.move_file = &std_move_file,
	.file_exists = fn (p) => file::is_file(p),
	.dir_exists = fn (p) => file::is_dir(p),
	.modified_time = &std_modified_time,
	.read_dir = &std_read_dir,
	.read_file = fn (allocator, p) => file::load(allocator, p),
};

<* The platform slot table and the state it works on. *>
struct Platform
{
	Api api;
	State state;
}

<* @param [&inout] self *>
fn bool Platform.setup(&self) => self.api.setup(&self.state);
<* @param [&in] self *>
fn void Platform.cleanup(&self) => self.api.cleanup();
<*
 @param [&in] self
 @param [&out] out
*>
fn bool Platform.poll_event(&self, Event* out) => self.api.poll_event(out);
<* @param [&inout] self *>
fn bool Platform.pump(&self) => self.api.pump(&self.state);
<* @param [&in] self *>
fn bool Platform.update(&self) => self.api.update(&self.state);
<* @param [&in] self *>
fn void Platform.sleep(&self, Millis ms) => self.api.sleep(ms);
<* @param [&in] self *>
fn Millis Platform.timestamp(&self) => self.api.timestamp();
<* @param [&in] self *>
fn DateTime Platform.datetime(&self) => self.api.datetime();
<* @param [&in] self *>
fn bool Platform.copy_file(&self, String from, String to) => self.api.copy_file(from, to);
<* @param [&in] self *>
fn bool Platform.delete_file(&self, String path) => self.api.delete_file(path);
<* @param [&in] self *>
fn bool Platform.move_file(&self, String from, String to) => self.api.move_file(from, to);
<* @param [&in] self *>
fn bool Platform.file_exists(&self, String path) => self.api.file_exists(path);
<* @param [&in] self *>
fn bool Platform.dir_exists(&self, String path) => self.api.dir_exists(path);
<* @param [&in] self *>
fn long Platform.modified_time(&self, String path) => self.api.modified_time(path);

<*
 The entries of `dir` whose names contain `filter` (all of them if it is
 empty), allocated with `allocator`. Easiest with the temp allocator, inside
 an `@pool`.

 @param [&in] self
*>
fn String[] Platform.read_dir(&self, Allocator allocator, String dir, String filter = "", bool recursive = false)
{
	String[] names = self.api.read_dir(allocator, dir, recursive);
	if (!filter) return names;
	usz kept = 0;
	foreach (name : names)
	{
		if (name.contains(filter))
		{
			names[kept++] = name;
			continue;
		}
		name.free(allocator);
	}
	return names[:kept];
}

<*
 @param [&in] self
 @return? io::FILE_NOT_FOUND, file::load! : "the file did not read"
*>
fn char[]? Platform.read_file(&self, Allocator allocator, String path) => self.api.read_file(allocator, path);

<*
 @param [&in] self
 @return? io::FILE_NOT_FOUND, file::load! : "the file did not read"
*>
fn String? Platform.read_text(&self, Allocator allocator, String path) => (String)self.api.read_file(allocator, path);

<* @param [&in] self *>
fn bool Platform.create_dir(&self, String dir, bool recursive = true) => path::mkdir(dir, recursive) ?? false;
<* @param [&in] self *>
fn bool Platform.delete_dir(&self, String dir) => path::rmdir(dir) ?? false;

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
