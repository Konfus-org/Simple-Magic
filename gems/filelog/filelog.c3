<*
 Logs to the console and to `<root>/logs/<app name>.log`.
*>
module filelog;
import std::io, std::time, magic;

const String LOG_FOLDER = "logs";

<* An open log file, or none: console logging goes on without one. *>
struct LogFile @private
{
    File file;
    bool is_open;
}

<*
 Opens `name` for appending. On failure the log stays closed.

 @param [in] name
*>
fn bool LogFile.open(&self, String name)
{
    if (try opened = file::open(name, "a"))
    {
        self.file = opened;
        self.is_open = true;
    }
    return self.is_open;
}

<*
 Appends one line. A file that fails to take it is closed, so one bad disk
 does not cost a failed write per message; the console still gets them.

 @param [in] text
*>
fn void LogFile.write_line(&self, String text)
{
    if (!self.is_open) return;
    if (catch self.file.write(text), self.file.write("\n"), self.file.flush())
    {
        io::eprintn("filelog: writing the log file failed; logging to the console only.");
        self.close();
    }
}

fn void LogFile.close(&self)
{
    if (!self.is_open) return;
    self.is_open = false;
    if (catch self.file.close()) io::eprintn("filelog: closing the log file failed.");
}

<* @param [&inout] context : "the LogFile" *>
fn void write_line(void* context, log::Level level, String file, int line, String message)
{
    @pool()
    {
        std::time::DateTime now = datetime::now();
        String stamp = string::tformat("%04d-%02d-%02d %02d:%02d:%02d.%03d",
            now.year, now.month.ordinal + 1, now.day, now.hour, now.min, now.sec, now.usec / 1000);
        String text = string::tformat("[%s] [%s] %s:%d: %s", stamp, level, file, line, message);
        io::printn(text);
        ((LogFile*)context).write_line(text);
    };
}

<* @param [&inout] owner *>
fn void on_load(App* owner, void** state)
{
    LogFile* log_file = alloc::new(owner.memory.allocator(LOGGING), LogFile);
    @pool()
    {
        String folder = string::tformat("%s/%s", owner.dirs.root, LOG_FOLDER);
        String name = string::tformat("%s/%s.log", folder, owner.name);
        bool has_folder = owner.platform.create_dir(folder) || owner.platform.dir_exists(folder);
        if (!has_folder || !log_file.open(name))
        {
            owner.log.warn("The file log could not open '%s'; logging to the console only.", name);
        }
    };
    owner.log.register(&write_line, log_file);
    *state = log_file;
}

<* @param [&inout] owner *>
fn void on_unload(App* owner, void** state)
{
    // Unregistered before the file closes, and both before this library is unmapped.
    owner.log.unregister(&write_line);
    LogFile* log_file = *state;
    log_file.close();
    alloc::free(owner.memory.allocator(LOGGING), log_file);
    *state = null;
}

fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(desc, abi, "filelog", "1.0", "Console and file logging", "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload });
}
