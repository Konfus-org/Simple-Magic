<* The files of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import std::collections::list, std::hash::fnv64a, std::io, libc, magic;

// --- Constants and faults ---

const platform::FileSystemApi FILE_SYSTEM_DEFAULTS = {
    .copy_file = &std_copy_file,
    .delete_file = fn(files, p) => @ok(file::delete(p)),
    .move_file = &std_move_file,
    .has_file = fn(files, p) => file::is_file(p),
    .has_dir = fn(files, p) => file::is_dir(p),
    .create_dir = fn(files, p) => path::mkdir(p, true) ?? false,
    .delete_dir = fn(files, p) => path::rmdir(p) ?? false,
    .modified_time = &std_modified_time,
    .read_dir = &std_read_dir,
    .stat_dir = &std_stat_dir,
    .try_read_file = &std_try_read_file,
    .write_file = &std_write_file,
};

<* No text has it, in practice. *>
const ulong HASH_OF_TWO = ulong::max;

<* The file is not there, or it did not read. *>
excuse FILE_NOT_FOUND;

// --- Types ---

<* The functions of the files. *>
struct FileSystemApi
{
    platform::TwoPathFn copy_file;
    platform::PathFn delete_file;
    platform::TwoPathFn move_file;
    platform::PathFn has_file;
    platform::PathFn has_dir;
    platform::PathFn create_dir; // With each folder above it.
    platform::PathFn delete_dir;
    platform::ModifiedTimeFn modified_time;
    platform::ReadDirFn read_dir;
    platform::StatDirFn stat_dir;
    platform::ReadFileFn try_read_file;
    platform::WriteFileFn write_file; // At the end of the file. Makes the file if there is none.
}

<* A file that was read, as it was then. *>
struct FileRead
{
    String path; // Owned, from the allocator of the list.
    ulong hash; // Of its text. 0 if there was no such file, and `HASH_OF_TWO` if it changed between two reads.
}

<* One file or folder in a folder. *>
struct FileStat
{
    String name;
    chrono::Nanos modified; // The same stamp as `modified_time` gives.
    bool is_folder;
}

<* The files and the folders of the disk. *>
struct FileSystem
{
    platform::FileSystemApi api;
    void* backend; // The data of the implementation.
    platform::FileWatcher watcher;
    List{platform::FileRead}* reads; // Gets each file that `try_read_text` reads, one time. Null for none. Not owned.
}

<* @param [&inout] files *>
alias TwoPathFn = fn bool(platform::FileSystem* files, String from, String to);

<* @param [&inout] files *>
alias PathFn = fn bool(platform::FileSystem* files, String path);

<*
 @param [&inout] files
 @param [in] data
*>
alias WriteFileFn = fn bool(platform::FileSystem* files, String path, char[] data);

<*
 @param [&inout] files
 @return "a stamp that changes when the file changes; 0 if there is no such file"
*>
alias ModifiedTimeFn = fn chrono::Nanos(platform::FileSystem* files, String path);

<* @param [&inout] files *>
alias ReadDirFn = fn String[](platform::FileSystem* files, Allocator allocator, String path, bool recursive);

<*
 @param [&inout] files
 @return "what is in the folder, but not below it; the array and each name are from `allocator`"
*>
alias StatDirFn = fn FileStat[](platform::FileSystem* files, Allocator allocator, String path);

<*
 @param [&inout] files
 @return? platform::FILE_NOT_FOUND
*>
alias ReadFileFn = fn char[]?(platform::FileSystem* files, Allocator allocator, String path);

// --- Public API ---

<* @param [&inout] self *>
fn bool FileSystem.copy_file(&self, String from, String to) => self.api.copy_file(self, from, to);

<* @param [&inout] self *>
fn bool FileSystem.delete_file(&self, String path) => self.api.delete_file(self, path);

<* @param [&inout] self *>
fn bool FileSystem.move_file(&self, String from, String to) => self.api.move_file(self, from, to);

<* @param [&inout] self *>
fn bool FileSystem.has_file(&self, String path) => self.api.has_file(self, path);

<* @param [&inout] self *>
fn bool FileSystem.has_dir(&self, String path) => self.api.has_dir(self, path);

<* @param [&inout] self *>
fn bool FileSystem.create_dir(&self, String dir) => self.api.create_dir(self, dir);

<* @param [&inout] self *>
fn bool FileSystem.delete_dir(&self, String dir) => self.api.delete_dir(self, dir);

<*
 @param [&inout] self
 @return "a stamp that changes when the file changes; 0 if there is no such file"
*>
fn chrono::Nanos FileSystem.modified_time(&self, String path) => self.api.modified_time(self, path);

<*
 Gives the entries of `dir` that have `filter` in their names, or all the entries if `filter` is empty. A name has `/`
 between its folders on each system, so that one file always has the same path.

 @param [&inout] self
 @return "names from `allocator`: free each name, then the array"
*>
fn String[] FileSystem.read_dir(&self, Allocator allocator, String dir, String filter = "", bool recursive = false)
{
    String[] names = self.api.read_dir(self, allocator, dir, recursive);
    $if env::WIN32:
        foreach (name : names) foreach (&c : name) if (*c == '\\') *c = '/';
    $endif
    if (!filter) return names;
    usz kept;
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
 Gives the files and the folders in `dir` with their stamps. On Windows this is much faster than one call of
 `modified_time` for each file.

 @param [&inout] self
 @return "from `allocator`: free each name, then the array"
*>
fn FileStat[] FileSystem.stat_dir(&self, Allocator allocator, String dir) => self.api.stat_dir(self, allocator, dir);

<*
 @param [&inout] self
 @return? platform::FILE_NOT_FOUND
*>
fn String? FileSystem.try_read_text(&self, Allocator allocator, String path)
{
    char[]? data = self.api.try_read_file(self, allocator, path);
    // Also a file that is not there, because it can be there later. The hash is of this text, because a person can save
    // the file again at any time.
    if (self.reads) keep_read(self.reads, path, platform::hash_of(data) ?? 0);
    return (String)data;
}

<*
 Writes `data` at the end of the file `path`, and makes the file if there is none.

 @param [&inout] self
 @param [in] data
 @return "false if the file did not take the data"
*>
fn bool FileSystem.write_file(&self, String path, char[] data) => self.api.write_file(self, path, data);

<*
 Gives the hash that a `FileRead` has.

 @param [in] data
*>
fn ulong hash_of(char[] data) => fnv64a::hash(data);

// --- Private API ---

module magic::platform @private;
import std::collections::list, std::io, std::os, libc, magic;

<* @param [&inout] reads *>
fn void keep_read(List{platform::FileRead}* reads, String path, ulong hash)
{
    foreach (&read : *reads)
    {
        if (read.path != path) continue;
        if (read.hash != hash) read.hash = HASH_OF_TWO;
        return;
    }
    reads.push({ path.copy(reads.allocator), hash });
}

<* @param [&in] files *>
fn bool std_copy_file(platform::FileSystem* files, String from, String to) => @pool()
{
    char[]? data = file::load_temp(from);
    if (catch data) return false;
    return @ok(file::save(to, data));
}

<* @param [&in] files *>
fn bool std_move_file(platform::FileSystem* files, String from, String to) => @pool()
{
    return libc::rename(from.zstr_tcopy(), to.zstr_tcopy()) == 0;
}

<* @param [&in] files *>
fn chrono::Nanos std_modified_time(platform::FileSystem* files, String path) => @pool()
{
    // Not `file::last_modified`, which gives whole seconds: a second save in the same second would be no change.
    $if env::WIN32:
        Win32_FILE_ATTRIBUTE_DATA data;
        WString? name = path.to_temp_wstring();
        if (catch name) return 0;
        if (!win32::getFileAttributesExW(name, STANDARD, &data)) return 0;
        return stamp_of(data.ftLastWriteTime);
    $else
        return (std_stat(path) ?? (FileStat){}).modified;
    $endif
}

<* @param [&in] files *>
fn FileStat[] std_stat_dir(platform::FileSystem* files, Allocator allocator, String dir) => @pool()
{
    List{FileStat} found;
    found.init(allocator);
    $if env::WIN32:
        WString? pattern = string::tformat("%s/*", dir).to_temp_wstring();
        if (catch pattern) return {};
        Win32_WIN32_FIND_DATAW data;
        Win32_HANDLE search = win32::findFirstFileW(pattern, &data);
        if (search == win32::INVALID_HANDLE_VALUE) return {};
        defer win32::findClose(search);
        do
        {
            String? name = string::tfrom_wstring((WString)&data.cFileName);
            if (catch name) continue;
            if (name == "." || name == "..") continue;
            bool is_folder = data.dwFileAttributes & win32::FILE_ATTRIBUTE_DIRECTORY != 0;
            // A link to a folder above would make a search that has no end.
            if (is_folder && data.dwFileAttributes & win32::FILE_ATTRIBUTE_REPARSE_POINT != 0) continue;
            found.push({ name.copy(allocator), stamp_of(data.ftLastWriteTime), is_folder });
        } while (win32::findNextFileW(search, &data));
    $else
        foreach (name : std_read_dir(files, tmem, dir, false))
        {
            String path = string::tformat("%s/%s", dir, name);
            FileStat? info = std_stat(path);
            if (catch info) continue;
            // A link to a folder above would make a search that has no end.
            if (info.is_folder && os::native_is_link(path)) continue;
            info.name = name.copy(allocator);
            found.push(info);
        }
    $endif
    return found.array_view();
}

<* Gives the nanoseconds of a time of Windows, which counts in units of 100. *>
fn chrono::Nanos stamp_of(Win32_FILETIME time) @feat(WIN32)
{
    return (chrono::Nanos)(((ulong)time.dwHighDateTime << 32 | time.dwLowDateTime) * 100);
}

<*
 Gives the stamp of the file, and says if it is a folder. The name stays empty.

 @return? platform::FILE_NOT_FOUND
*>
fn FileStat? std_stat(String path) @feat(!WIN32)
{
    Stat stat;
    if (catch os::native_stat(&stat, path)) return platform::FILE_NOT_FOUND~;
    $if env::DARWIN:
        long modified = (long)stat.st_mtimespec.s * 1_000_000_000 + (long)stat.st_mtimespec.ns;
    $else
        long modified = (long)stat.st_mtime * 1_000_000_000 + (long)stat.st_mtime_nsec;
    $endif
    return { .modified = (chrono::Nanos)modified, .is_folder = os::native_is_dir(path) };
}

<* @param [&in] files *>
fn String[] std_read_dir(platform::FileSystem* files, Allocator allocator, String dir, bool recursive) => @pool()
{
    PathList? found = path::ls(tmem, path::tnew(dir) ?? (Path)dir, recursive: recursive);
    if (catch found) return {};
    String[] names = alloc::new_array(allocator, String, found.len());
    foreach (i, p : found) names[i] = ((String)p).copy(allocator);
    return names;
}

<*
 @param [&in] files
 @return? platform::FILE_NOT_FOUND
*>
fn char[]? std_try_read_file(platform::FileSystem* files, Allocator allocator, String path)
{
    return file::load(allocator, path) ?? platform::FILE_NOT_FOUND~;
}

<*
 @param [&in] files
 @param [in] data
*>
fn bool std_write_file(platform::FileSystem* files, String path, char[] data)
{
    File? file = file::open(path, "ab");
    if (catch file) return false;
    bool written = @ok(file.write(data));
    return @ok(file.close()) && written;
}
