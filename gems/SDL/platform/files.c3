<* Files and folders through SDL. *>
module sdl_platform;
import std::io, magic, sdl3;

fn bool copy_file(Platform* platform, String from, String to) => @pool()
{
    return sdl3::copy_file(from.zstr_tcopy(), to.zstr_tcopy());
}

fn bool delete_file(Platform* platform, String path) => @pool() { return sdl3::remove_path(path.zstr_tcopy()); }

fn bool move_file(Platform* platform, String from, String to) => @pool()
{
    return sdl3::rename_path(from.zstr_tcopy(), to.zstr_tcopy());
}

fn bool file_exists(Platform* platform, String path) => path_is(path, FILE);

fn bool dir_exists(Platform* platform, String path) => path_is(path, DIRECTORY);

<* SDL keeps modification times in nanoseconds: finer than the standard library's seconds. *>
fn long modified_time(Platform* platform, String path) => @pool()
{
    sdl3::PathInfo info;
    if (!sdl3::get_path_info(path.zstr_tcopy(), &info)) return 0;
    return info.modify_time;
}

fn String[] read_dir(Platform* platform, Allocator allocator, String path, bool recursive)
{
    CInt count;
    ZString* entries;
    @pool()
    {
        // SDL globs recursively when given no pattern; "*" stops at the top level.
        entries = sdl3::glob_directory(path.zstr_tcopy(), recursive ? null : "*", 0, &count);
    };
    if (!entries) return {};
    defer sdl3::free(entries);
    String[] names = alloc::new_array(allocator, String, count);
    foreach (i, &name : names) *name = entries[i].copy(allocator);
    return names;
}

<* @return? io::FILE_NOT_FOUND *>
fn char[]? read_file(Platform* platform, Allocator allocator, String path)
{
    usz size;
    void* data;
    @pool() { data = sdl3::load_file(path.zstr_tcopy(), &size); };
    if (!data) return io::FILE_NOT_FOUND~;
    defer sdl3::free(data);
    return alloc::clone_slice(allocator, ((char*)data)[:size]);
}

module sdl_platform @private;
import std::io, magic, sdl3;

fn bool path_is(String path, PathType type) => @pool()
{
    sdl3::PathInfo info;
    return sdl3::get_path_info(path.zstr_tcopy(), &info) && info.type == type;
}
