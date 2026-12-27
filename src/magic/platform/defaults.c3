<* The standard library behind the platform defaults: time, files and libraries with no platform gem. *>
module magic::platform @private;
import std::io, std::os, std::time, std::thread, libc, magic;

fn void std_sleep(Platform* platform, Millis ms)
{
    if (ms > 0) (void)thread::sleep(time::us((long)(ms * 1000)));
}

<* The monotonic clock: counted from wherever the system counts it, which is all a frame's delta needs. *>
fn Millis std_timestamp(Platform* platform) => (Millis)std::time::clock::now() / 1_000_000.0;

fn chrono::DateTime std_datetime(Platform* platform)
{
    std::time::DateTime now = datetime::now();
    return {
        .year = now.year,
        .month = (char)now.month.ordinal + 1,
        .day = (char)now.day,
        .hour = (char)now.hour,
        .minute = (char)now.min,
        .second = (char)now.sec,
        .millisecond = (ushort)(now.usec / 1000),
    };
}

fn bool std_copy_file(Platform* platform, String from, String to) => @pool()
{
    char[]? data = file::load_temp(from);
    if (catch data) return false;
    return @ok(file::save(to, data));
}

fn bool std_move_file(Platform* platform, String from, String to) => @pool()
{
    return libc::rename(from.zstr_tcopy(), to.zstr_tcopy()) == 0;
}

<* The standard library only has whole seconds: microseconds, scaled to nanoseconds. *>
fn long std_modified_time(Platform* platform, String path)
{
    Time? modified = file::last_modified(path);
    if (catch modified) return 0;
    return (long)modified * 1000;
}

fn String[] std_read_dir(Platform* platform, Allocator allocator, String dir, bool recursive) => @pool()
{
    PathList? found = path::ls(tmem, path::tnew(dir) ?? (Path)dir, recursive: recursive);
    if (catch found) return {};
    String[] names = alloc::new_array(allocator, String, found.len());
    foreach (i, p : found) names[i] = ((String)p).copy(allocator);
    return names;
}

fn void* std_open_library(Platform* platform, String path) => @pool()
{
    DylibHandle? library = os::dlopen_try(path.zstr_tcopy(), { .resolve_now = true });
    if (catch err = library)
    {
        if (platform.log) platform.log.error("'%s' did not open: %s", path, err);
        return null;
    }
    return (void*)library;
}

fn void std_close_library(Platform* platform, void* library) => ((DylibHandle)library).close();

fn void* std_find_symbol(Platform* platform, void* library, ZString name)
    => os::dlsym_try((DylibHandle)library, name) ?? null;

<* A library is known by where it is mapped. *>
fn void* std_library_of(Platform* platform, void* address)
{
    $switch:
        $case env::LINUX:
            Linux_Dl_info info;
            if (!linux::dladdr(address, &info)) return null;
            return info.dli_fbase;
        $case env::DARWIN:
            Darwin_Dl_info info;
            if (!darwin::dladdr(address, &info)) return null;
            return info.dli_fbase;
        $case env::WIN32:
            const Win32_DWORD FROM_ADDRESS = 0x4;
            const Win32_DWORD UNCHANGED_REFCOUNT = 0x2;
            Win32_HMODULE handle;
            const Win32_DWORD FLAGS = FROM_ADDRESS | UNCHANGED_REFCOUNT;
            if (!win32::getModuleHandleExW(FLAGS, (Win32_LPCWSTR)address, &handle)) return null;
            return (void*)handle;
        $default:
            return null;
    $endswitch
}
