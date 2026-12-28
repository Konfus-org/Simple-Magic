<* The files of an app, and the functions that a platform gem can replace. *>
module magic::platform;
import std::io, libc, magic;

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
    .try_read_file = &std_try_read_file,
    .write_file = &std_write_file,
};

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
    platform::ReadFileFn try_read_file;
    platform::WriteFileFn write_file; // At the end of the file. Makes the file if there is none.
}

<* The files and the folders of the disk. *>
struct FileSystem
{
    platform::FileSystemApi api;
    void* backend; // The data of the implementation.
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
 Gives the entries of `dir` that have `filter` in their names, or all the entries if `filter` is empty.

 @param [&inout] self
 @return "names from `allocator`: free each name, then the array"
*>
fn String[] FileSystem.read_dir(&self, Allocator allocator, String dir, String filter = "", bool recursive = false)
{
    String[] names = self.api.read_dir(self, allocator, dir, recursive);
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
 @param [&inout] self
 @return? platform::FILE_NOT_FOUND
*>
fn String? FileSystem.try_read_text(
    &self,
    Allocator allocator,
    String path
) => (String)self.api.try_read_file(self, allocator, path);

<*
 Writes `data` at the end of the file `path`, and makes the file if there is none.

 @param [&inout] self
 @param [in] data
 @return "false if the file did not take the data"
*>
fn bool FileSystem.write_file(&self, String path, char[] data) => self.api.write_file(self, path, data);

// --- Private API ---

module magic::platform @private;
import std::io, std::time, libc, magic;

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
fn chrono::Nanos std_modified_time(platform::FileSystem* files, String path)
{
    Time? modified = file::last_modified(path);
    if (catch modified) return 0;
    // The standard library gives microseconds.
    return (chrono::Nanos)modified * 1000;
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
