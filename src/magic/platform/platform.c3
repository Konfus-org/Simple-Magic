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
import std::io, magic;

struct State
{
	String name;
	Window window;
	input::State input;
	void* native_window; // The platform's own window handle, for a render backend to draw on.
}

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
