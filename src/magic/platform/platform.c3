<*
 The platform: a window, its events and input, time, files and libraries.

 What the platform can do is a table of function pointers, `Api`.
 A platform gem supplies the entries it implements; the rest keep their
 defaults. The window entries default to doing nothing (no window, so the app
 stops on its first pump), but time, files and libraries default to the C3
 standard library, so the engine can sleep, tell the time, read files and
 load gems with no platform gem at all.

 The app owns a `Platform`: the table and the state it works on, with a
 method for everything the table can do. Entries are named by reflection
 (`magic::platform::Api.setup`, ...): see `Apis.register` and
 `gems::@implements`.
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

<* The platform Api, the state it works on, and what its implementation needs. *>
struct Platform
{
    Api api;
    State state;
    Log* log;      // Where the implementation logs. Not owned.
    void* backend; // The implementation's own: a platform gem's window and such.
}

<* @param [&inout] self *>
fn bool Platform.setup(&self) => self.api.setup(self);

<* @param [&inout] self *>
fn void Platform.cleanup(&self) => self.api.cleanup(self);

<*
 @param [&inout] self
 @param [&out] out
*>
fn bool Platform.poll_event(&self, Event* out) => self.api.poll_event(self, out);

<* @param [&inout] self *>
fn bool Platform.pump(&self) => self.api.pump(self);

<* @param [&inout] self *>
fn bool Platform.set_window(&self) => self.api.set_window(self);

<* @param [&inout] self *>
fn void Platform.sleep(&self, Millis ms) => self.api.sleep(self, ms);

<* @param [&inout] self *>
fn Millis Platform.timestamp(&self) => self.api.timestamp(self);

<* @param [&inout] self *>
fn DateTime Platform.datetime(&self) => self.api.datetime(self);

<* @param [&inout] self *>
fn bool Platform.copy_file(&self, String from, String to) => self.api.copy_file(self, from, to);

<* @param [&inout] self *>
fn bool Platform.delete_file(&self, String path) => self.api.delete_file(self, path);

<* @param [&inout] self *>
fn bool Platform.move_file(&self, String from, String to) => self.api.move_file(self, from, to);

<* @param [&inout] self *>
fn bool Platform.file_exists(&self, String path) => self.api.file_exists(self, path);

<* @param [&inout] self *>
fn bool Platform.dir_exists(&self, String path) => self.api.dir_exists(self, path);

<* @param [&inout] self *>
fn bool Platform.create_dir(&self, String dir) => self.api.create_dir(self, dir);

<* @param [&inout] self *>
fn bool Platform.delete_dir(&self, String dir) => self.api.delete_dir(self, dir);

<* @param [&inout] self *>
fn long Platform.modified_time(&self, String path) => self.api.modified_time(self, path);

<*
 The entries of `dir` whose names contain `filter` (all of them if it is
 empty), allocated with `allocator`. Easiest with the temp allocator, inside
 an `@pool`.

 @param [&inout] self
*>
fn String[] Platform.read_dir(&self, Allocator allocator, String dir, String filter = "", bool recursive = false)
{
    String[] names = self.api.read_dir(self, allocator, dir, recursive);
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
 @param [&inout] self
 @return? io::FILE_NOT_FOUND, file::load! : "the file did not read"
*>
fn String? Platform.read_text(&self, Allocator allocator, String path)
    => (String)self.api.read_file(self, allocator, path);

<*
 @param [&inout] self
 @return "the opened library; null if it did not open"
*>
fn void* Platform.open_library(&self, String path) => self.api.open_library(self, path);

<* @param [&inout] self *>
fn void Platform.close_library(&self, void* library) => self.api.close_library(self, library);

<*
 @param [&inout] self
 @return "where `name` is in the library; null if it exports no such thing"
*>
fn void* Platform.find_symbol(&self, void* library, ZString name) => self.api.find_symbol(self, library, name);

<*
 The library `address` lies in, as something to compare: see `library_holds`.

 @param [&inout] self
*>
fn void* Platform.library_of(&self, void* address) => address ? self.api.library_of(self, address) : null;

<*
 True if `address` lies in `library` (what `library_of` answered). A null library holds nothing.

 @param [&inout] self
*>
fn bool Platform.library_holds(&self, void* library, void* address) => library && self.library_of(address) == library;
