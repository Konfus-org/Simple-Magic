<* The platform of an app: a window, its events and input, time, files and libraries. *>
module magic::platform;
import std::io, magic;

<* The window and the input of one frame, as the app and the platform share them. *>
struct State
{
    String name;
    Window window;
    input::State input;
    void* native_window; // The window handle of the platform. A render backend draws on it.
}

<* The `Api` of a platform, the state that it works on, and the data of its implementation. *>
struct Platform
{
    Api api;
    State state;
    Log* log;      // The implementation logs here. Not owned.
    void* backend; // The data of the implementation, such as the window of a platform gem.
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
fn bool Platform.has_file(&self, String path) => self.api.has_file(self, path);

<* @param [&inout] self *>
fn bool Platform.has_dir(&self, String path) => self.api.has_dir(self, path);

<* @param [&inout] self *>
fn bool Platform.create_dir(&self, String dir) => self.api.create_dir(self, dir);

<* @param [&inout] self *>
fn bool Platform.delete_dir(&self, String dir) => self.api.delete_dir(self, dir);

<*
 @param [&inout] self
 @return "a stamp that changes when the file changes; 0 if there is no such file"
*>
fn Nanos Platform.modified_time(&self, String path) => self.api.modified_time(self, path);

<*
 Gives the entries of `dir` that have `filter` in their names, or all the entries if `filter` is empty.

 @param [&inout] self
 @return "names from `allocator`: free each name, then the array"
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
 Writes `data` at the end of the file `path`, and makes the file if there is none.

 @param [&inout] self
 @param [in] data
 @return "false if the file did not take the data"
*>
fn bool Platform.write_file(&self, String path, char[] data) => self.api.write_file(self, path, data);

<*
 @param [&inout] self
 @return "the opened library; null if it did not open"
*>
fn void* Platform.open_library(&self, String path) => self.api.open_library(self, path);

<*
 @param [&inout] self
 @param [&in] library
*>
fn void Platform.close_library(&self, void* library) => self.api.close_library(self, library);

<*
 @param [&inout] self
 @param [&in] library
 @return "where `name` is in the library; null if the library exports no such name"
*>
fn void* Platform.find_symbol(&self, void* library, ZString name) => self.api.find_symbol(self, library, name);

<*
 @param [&inout] self
 @param [in] address
 @return "a value that only the library of `address` has, to compare with `has_address`; null if there is none"
*>
fn void* Platform.library_of(&self, void* address) => address ? self.api.library_of(self, address) : null;

<*
 Says if `address` is in `library`, where `library` is a result of `library_of`.

 @param [&inout] self
 @param [in] library : "null has no address"
 @param [in] address
*>
fn bool Platform.has_address(&self, void* library, void* address) => library && self.library_of(address) == library;
