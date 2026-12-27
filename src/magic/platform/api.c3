<*
 What a platform can do: a table of function pointers a platform gem
 implements. Every entry is handed the `Platform` it is called on, and
 through it the log and whatever the implementation keeps in `backend`.
*>
module magic::platform;
import std::io, magic;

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
 A stamp that changes whenever the file does, in nanoseconds; 0 if there is no such file.

 @param [&inout] platform
*>
alias ModifiedTimeFn = fn long(Platform* platform, String path);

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

<* @param [&inout] platform *>
alias CloseLibraryFn = fn void(Platform* platform, void* library);

<*
 @param [&inout] platform
 @return "where `name` is in the library; null if it exports no such thing"
*>
alias FindSymbolFn = fn void*(Platform* platform, void* library, ZString name);

<*
 @param [&inout] platform
 @return "what tells the library `address` lies in from every other (the program counts as one); null if it lies in none"
*>
alias LibraryOfFn = fn void*(Platform* platform, void* address);

struct Api
{
    SetupFn setup;           // Open the window `state` asks for.
    CleanupFn cleanup;
    PollEventFn poll_event;
    SetupFn pump;            // Take the window and input as they are now into `state`; false once the window is gone.
    SetupFn set_window;      // Make the window what `state` says.
    SleepFn sleep;
    TimestampFn timestamp;
    DateTimeFn datetime;
    TwoPathFn copy_file;
    PathFn delete_file;
    TwoPathFn move_file;
    PathFn file_exists;
    PathFn dir_exists;
    PathFn create_dir;       // With every folder above it.
    PathFn delete_dir;
    ModifiedTimeFn modified_time;
    ReadDirFn read_dir;
    ReadFileFn read_file;
    OpenLibraryFn open_library;
    CloseLibraryFn close_library;
    FindSymbolFn find_symbol;
    LibraryOfFn library_of;
}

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
    .file_exists = fn (platform, p) => file::is_file(p),
    .dir_exists = fn (platform, p) => file::is_dir(p),
    .create_dir = fn (platform, p) => path::mkdir(p, true) ?? false,
    .delete_dir = fn (platform, p) => path::rmdir(p) ?? false,
    .modified_time = &std_modified_time,
    .read_dir = &std_read_dir,
    .read_file = fn (platform, allocator, p) => file::load(allocator, p),
    .open_library = &std_open_library,
    .close_library = &std_close_library,
    .find_symbol = &std_find_symbol,
    .library_of = &std_library_of,
};
