<* The table of functions that a platform gem can replace. *>
module magic::platform;
import std::io, magic;

<* The file extension of a dynamic library on this OS. *>
const String LIBRARY_EXT = env::WIN32 ? ".dll" : env::DARWIN ? ".dylib" : ".so";

<* @param [&inout] platform *>
alias SetupFn = fn bool(Platform* platform);

<* @param [&inout] platform *>
alias CleanupFn = fn void(Platform* platform);

<*
 @param [&inout] platform
 @param [&out] out
*>
alias PollEventFn = fn bool(Platform* platform, Event* out);

<* @param [&inout] platform *>
alias SleepFn = fn void(Platform* platform, Millis ms);

<* @param [&inout] platform *>
alias TimestampFn = fn Millis(Platform* platform);

<* @param [&inout] platform *>
alias DateTimeFn = fn DateTime(Platform* platform);

<* @param [&inout] platform *>
alias TwoPathFn = fn bool(Platform* platform, String from, String to);

<* @param [&inout] platform *>
alias PathFn = fn bool(Platform* platform, String path);

<*
 @param [&inout] platform
 @param [in] data
*>
alias WriteFileFn = fn bool(Platform* platform, String path, char[] data);

<*
 @param [&inout] platform
 @return "a stamp that changes when the file changes; 0 if there is no such file"
*>
alias ModifiedTimeFn = fn Nanos(Platform* platform, String path);

<* @param [&inout] platform *>
alias ReadDirFn = fn String[](Platform* platform, Allocator allocator, String path, bool recursive);

<*
 @param [&inout] platform
 @return? io::FILE_NOT_FOUND, file::load! : "the file did not read"
*>
alias ReadFileFn = fn char[]?(Platform* platform, Allocator allocator, String path);

<*
 @param [&inout] platform
 @return "the opened library; null if it did not open"
*>
alias OpenLibraryFn = fn void*(Platform* platform, String path);

<*
 @param [&inout] platform
 @param [&in] library
*>
alias CloseLibraryFn = fn void(Platform* platform, void* library);

<*
 @param [&inout] platform
 @param [&in] library
 @return "where `name` is in the library; null if the library exports no such name"
*>
alias FindSymbolFn = fn void*(Platform* platform, void* library, ZString name);

<*
 @param [&inout] platform
 @param [&in] address
 @return "a value that only this library has; null if `address` is in no library, such as in the program"
*>
alias LibraryOfFn = fn void*(Platform* platform, void* address);

// The window entries do nothing, so an app with no platform gem stops on its first pump.
// The time, file and library entries use the C3 standard library, so the engine can load gems with no platform gem.
const Api DEFAULTS = {
    .setup = fn (platform) => false,
    .cleanup = fn (platform) {},
    .poll_event = fn (platform, out) => false,
    .pump = fn (platform) => false,
    .set_window = fn (platform) => false,
    .sleep = &std_sleep,
    .timestamp = &std_timestamp,
    .datetime = &std_datetime,
    .copy_file = &std_copy_file,
    .delete_file = fn (platform, p) => @ok(file::delete(p)),
    .move_file = &std_move_file,
    .has_file = fn (platform, p) => file::is_file(p),
    .has_dir = fn (platform, p) => file::is_dir(p),
    .create_dir = fn (platform, p) => path::mkdir(p, true) ?? false,
    .delete_dir = fn (platform, p) => path::rmdir(p) ?? false,
    .modified_time = &std_modified_time,
    .read_dir = &std_read_dir,
    .read_file = fn (platform, allocator, p) => file::load(allocator, p),
    .write_file = &std_write_file,
    .open_library = &std_open_library,
    .close_library = &std_close_library,
    .find_symbol = &std_find_symbol,
    .library_of = &std_library_of,
};

<* The functions of a platform, each of which a platform gem can replace. *>
struct Api
{
    SetupFn setup;           // Open the window that `state` asks for.
    CleanupFn cleanup;
    PollEventFn poll_event;
    SetupFn pump;            // Copy the window and the input into `state`. False when the window is gone.
    SetupFn set_window;      // Make the window what `state` says.
    SleepFn sleep;
    TimestampFn timestamp;
    DateTimeFn datetime;
    TwoPathFn copy_file;
    PathFn delete_file;
    TwoPathFn move_file;
    PathFn has_file;
    PathFn has_dir;
    PathFn create_dir;       // With each folder above it.
    PathFn delete_dir;
    ModifiedTimeFn modified_time;
    ReadDirFn read_dir;
    ReadFileFn read_file;
    WriteFileFn write_file;  // At the end of the file. Makes the file if there is none.
    OpenLibraryFn open_library;
    CloseLibraryFn close_library;
    FindSymbolFn find_symbol;
    LibraryOfFn library_of;
}
