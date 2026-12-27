<* Files and folders through SDL. *>
module sdl_platform;
import std::io, magic, sdl3;

module sdl_platform @private;
import std::io, magic, sdl3;

<* @param [&in] platform *>
fn bool copy_file(Platform* platform, String from, String to) => @pool()
{
    return sdl3::copy_file(from.zstr_tcopy(), to.zstr_tcopy());
}

<* @param [&in] platform *>
fn bool delete_file(Platform* platform, String path) => @pool()
{
    return sdl3::remove_path(path.zstr_tcopy());
}

<* @param [&in] platform *>
fn bool move_file(Platform* platform, String from, String to) => @pool()
{
    return sdl3::rename_path(from.zstr_tcopy(), to.zstr_tcopy());
}

<* @param [&in] platform *>
fn bool has_file(Platform* platform, String path) => is_path_type(path, FILE);

<* @param [&in] platform *>
fn bool has_dir(Platform* platform, String path) => is_path_type(path, DIRECTORY);

<* @param [&in] platform *>
fn Nanos modified_time(Platform* platform, String path) => @pool()
{
    sdl3::PathInfo info;
    if (!sdl3::get_path_info(path.zstr_tcopy(), &info)) return 0;
    return info.modify_time;
}

<* @param [&in] platform *>
fn String[] read_dir(Platform* platform, Allocator allocator, String path, bool recursive)
{
    CInt count;
    ZString* entries;
    @pool()
    {
        // With no pattern, SDL also gives the entries of each folder below. "*" gives only the top level.
        entries = sdl3::glob_directory(path.zstr_tcopy(), recursive ? null : "*", 0, &count);
    };
    if (!entries) return {};
    defer sdl3::free(entries);
    String[] names = alloc::new_array(allocator, String, count);
    foreach (i, &name : names) *name = entries[i].copy(allocator);
    return names;
}

<*
 @param [&in] platform
 @return? io::FILE_NOT_FOUND
*>
fn char[]? read_file(Platform* platform, Allocator allocator, String path)
{
    usz size;
    void* data;
    @pool()
    {
        data = sdl3::load_file(path.zstr_tcopy(), &size);
    };
    if (!data) return io::FILE_NOT_FOUND~;
    defer sdl3::free(data);
    return alloc::clone_slice(allocator, ((char*)data)[:size]);
}

fn bool is_path_type(String path, PathType type) => @pool()
{
    sdl3::PathInfo info;
    return sdl3::get_path_info(path.zstr_tcopy(), &info) && info.type == type;
}
