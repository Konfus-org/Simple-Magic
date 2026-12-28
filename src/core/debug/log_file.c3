<* The log files of an app: one file for each day, in the folder `logs` of the app. *>
module magic::debug;
import std::io, std::sort, magic;

const String LOG_FOLDER = "logs";

<* The number of log files that an app keeps, with the file of today. *>
const usz KEPT_LOG_FILES = 10;

<* A logger that writes to the console and to `<root>/logs/<app name>_<date>.log`. *>
struct LogFile
{
    platform::Files* files; // Not owned.
    platform::Clock* clock; // Not owned.
    Allocator allocator;
    String folder; // Owned.
    String name; // Owned.
    char day; // The day of the last line. 0 before the first line.
    bool has_failed; // The file did not take a line. The console still gets the lines.
}

<*
 Copies the names. The first line makes the file.

 @param [&out] self
 @param [&in] files
 @param [&in] clock
 @param root : "the folder that holds `logs`"
*>
fn void LogFile.init(
    &self,
    Allocator allocator,
    platform::Files* files,
    platform::Clock* clock,
    String root,
    String app_name)
{
    *self = {
        .files = files,
        .clock = clock,
        .allocator = allocator,
        .folder = string::format(allocator, "%s/%s", root, LOG_FOLDER),
        .name = app_name.copy(allocator),
    };
}

<* @param [&inout] self *>
fn void LogFile.free(&self)
{
    self.folder.free(self.allocator);
    self.name.free(self.allocator);
}

<*
 The `Logger` of a `LogFile`.

 @param [&inout] context : "the LogFile"
*>
fn void write_to_file(void* context, debug::Level level, String file, int line, String message) => @pool()
{
    debug::LogFile* self = context;
    chrono::DateTime now = self.clock.datetime();
    String date = string::tformat("%04d-%02d-%02d", now.year, now.month, now.day);
    String text = string::tformat(
        "[%s %02d:%02d:%02d.%03d] [%s] %s:%d: %s\n",
        date,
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
    (void)io::stdout().flush(); // An abort does not write what stdout still holds.
    if (self.has_failed) return;

    bool is_new_day = now.day != self.day;
    self.day = now.day;
    if (is_new_day) self.files.create_dir(self.folder);
    if (!self.files.write_file(string::tformat("%s/%s_%s.log", self.folder, self.name, date), text))
    {
        // One warning, then no more writes, so that a bad disk does not fail one write for each line.
        io::eprintfn("Writing a log file in '%s' failed; logging to the console only.", self.folder);
        self.has_failed = true;
        return;
    }
    if (is_new_day) delete_old_files(self);
}

module magic::debug @private;
import std::io, std::sort, magic;

<*
 Deletes the oldest log files of the app, and keeps `KEPT_LOG_FILES`.

 @param [&in] self
*>
fn void delete_old_files(debug::LogFile* self) => @pool()
{
    String[] names = self.files.read_dir(tmem, self.folder, self.name);
    usz count = 0;
    foreach (name : names) if (is_log_name(name, self.name)) names[count++] = name;
    if (count <= KEPT_LOG_FILES) return;

    // The date is in the order year, month, day, so the order of the names is the order of the dates.
    String[] logs = names[:count];
    sort::quicksort(logs);
    foreach (name : logs[:count - KEPT_LOG_FILES])
    {
        self.files.delete_file(string::tformat("%s/%s", self.folder, name));
    }
}

<* Answers if `name` is `<app_name>_<date>.log`, so that the app deletes no other file. *>
fn bool is_log_name(String name, String app_name)
{
    const String PATTERN = "_0000-00-00.log";
    if (name.len != app_name.len + PATTERN.len || !name.starts_with(app_name)) return false;
    foreach (i, c : name[app_name.len..])
    {
        if (PATTERN[i] == '0' ? !c.is_digit() : c != PATTERN[i]) return false;
    }
    return true;
}
