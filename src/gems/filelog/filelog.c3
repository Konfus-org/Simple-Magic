<* A gem that logs to the console and to the file `<root>/logs/<app name>.log`. *>
module filelog;
import std::io, magic;

const String LOG_FOLDER @private = "logs";

<* The log file of the app. *>
struct LogFile @private
{
    platform::Files* files; // Not owned.
    platform::Clock* clock; // Not owned.
    String path; // Owned.
    bool is_open; // False when the file does not take lines. The console gets the lines in the two cases.
}

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "filelog",
        "1.0",
        "Console and file logging",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload }
    );
}

module filelog @private;
import std::io, magic;

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_load(app::Application* owner, void** state)
{
    Allocator allocator = owner.memory.allocator(LOGGING);
    LogFile* log_file = alloc::new(allocator, LogFile, { .files = &owner.files, .clock = &owner.clock });
    @pool()
    {
        String folder = string::tformat("%s/%s", owner.dirs.root, LOG_FOLDER);
        log_file.path = string::format(allocator, "%s/%s.log", folder, owner.name);
        bool has_folder = owner.files.create_dir(folder) || owner.files.has_dir(folder);
        // An empty write makes the file, and shows if the file takes data.
        log_file.is_open = has_folder && owner.files.write_file(log_file.path, "");
    };
    if (!log_file.is_open)
    {
        owner.log.warn("The file log could not open '%s'; logging to the console only.", log_file.path);
    }
    owner.log.register(&write_line, log_file);
    *state = log_file;
}

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_unload(app::Application* owner, void** state)
{
    // The logger goes before its data is freed and before the engine closes this library.
    owner.log.unregister(&write_line);
    Allocator allocator = owner.memory.allocator(LOGGING);
    LogFile* log_file = *state;
    log_file.path.free(allocator);
    alloc::free(allocator, log_file);
    *state = null;
}

<* @param [&inout] context : "the LogFile" *>
fn void write_line(void* context, debug::Level level, String file, int line, String message)
{
    LogFile* log_file = context;
    @pool()
    {
        chrono::DateTime now = log_file.clock.datetime();
        String text = string::tformat(
            "[%04d-%02d-%02d %02d:%02d:%02d.%03d] [%s] %s:%d: %s\n",
            now.year,
            now.month,
            now.day,
            now.hour,
            now.minute,
            now.second,
            now.millisecond,
            level,
            file,
            line,
            message
        );
        io::print(text);
        if (!log_file.is_open || log_file.files.write_file(log_file.path, text)) return;
        // One warning, then no more writes, so that a bad disk does not fail one write for each line.
        io::eprintn("filelog: writing the log file failed; logging to the console only.");
        log_file.is_open = false;
    };
}
