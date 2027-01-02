<* The sink that writes the log files of an app: one file for each day, in the folder `logs` of the app. *>
module magic::debug;
import std::sort, magic;

// --- Constants and faults ---

const String LOG_FOLDER @private = "logs";

<* The number of log files that an app keeps, with the file of today. *>
const usz KEPT_LOG_FILES @private = 10;

<* The characters, with the control characters, that a file name cannot have on each OS. *>
const String FORBIDDEN_IN_FILE_NAME @private = `<>:"/\|?*`;

// --- Types ---

<* Writes to `<root>/logs/<app name>_<date>.log`. *>
struct FileSink (debug::LogSink)
{
    debug::Log* log; // Gets a warning when the file does not take a line. Not owned.
    platform::FileSystem* files; // Not owned.
    platform::Clock* clock; // Not owned.
    Allocator allocator;
    String folder; // Owned.
    String name; // Owned.
    char day; // The day of the last line. 0 before the first line.
    bool has_failed; // The file did not take a line, and gets no more.
}

// --- Public API ---

<*
 Copies the names. The first line makes the file.

 @param [&out] self
 @param [&inout] log
 @param [&in] files
 @param [&in] clock
 @param root : "the folder that holds `logs`"
*>
fn void FileSink.init(
    &self,
    Allocator allocator,
    debug::Log* log,
    platform::FileSystem* files,
    platform::Clock* clock,
    String root,
    String app_name)
{
    *self = {
        .log = log,
        .files = files,
        .clock = clock,
        .allocator = allocator,
        .folder = string::format(allocator, "%s/%s", root, LOG_FOLDER),
        // Windows gives no error for a colon: it writes the lines where a person does not find them.
        .name = to_file_name(allocator, app_name),
    };
}

<* @param [&inout] self *>
fn void FileSink.free(&self)
{
    self.folder.free(self.allocator);
    self.name.free(self.allocator);
    *self = {};
}

<*
 @param [&inout] self
 @param [&in] line
*>
fn void FileSink.write(&self, debug::Line* line) @dynamic => @pool()
{
    if (self.has_failed) return;

    chrono::DateTime now = self.clock.datetime();
    bool is_new_day = now.day != self.day;
    self.day = now.day;
    if (is_new_day) self.files.create_dir(self.folder);
    String path = string::tformat("%s/%s_%04d-%02d-%02d.log", self.folder, self.name, now.year, now.month, now.day);
    if (!self.files.write_file(path, line.format(tmem, now)))
    {
        // Before the warning, which comes back here. One warning, so that a bad disk does not give one for each line.
        self.has_failed = true;
        self.log.warn("Writing in '%s' failed, so this run has no more log file.", self.folder);
        return;
    }
    if (is_new_day) self.delete_old_files();
}

// --- Private API ---

module magic::debug @private;
import std::sort, magic;

<* Answers if `name` is `<app_name>_<date>.log`, so that the app deletes no other file. *>
fn bool is_log_name(String name, String app_name)
{
    const String PATTERN = "_0000-00-00.log";
    if (name.len != app_name.len + PATTERN.len || !name.starts_with(app_name))
    {
        return false;
    }

    foreach (i, c : name[app_name.len..])
    {
        if (PATTERN[i] == '0' ? !c.is_digit() : c != PATTERN[i]) return false;
    }

    return true;
}

<*
 Deletes the oldest log files of the app, and keeps `KEPT_LOG_FILES`.

 @param [&in] self
*>
fn void FileSink.delete_old_files(&self) => @pool()
{
    String[] names = self.files.read_dir(tmem, self.folder, self.name);
    usz count;
    foreach (name : names)
    {
        if (is_log_name(name, self.name)) names[count++] = name;
    }
    if (count <= KEPT_LOG_FILES) return;

    // The date is in the order year, month, day, so the order of the names is the order of the dates.
    String[] logs = names[:count];
    sort::quicksort(logs);
    foreach (name : logs[:count - KEPT_LOG_FILES])
    {
        self.files.delete_file(string::tformat("%s/%s", self.folder, name));
    }
}

<*
 Gives a copy of `text` that each OS takes as a file name, with `_` in place of each character that it cannot have.
 It is a copy because `text` can be a literal, which is read-only.

 @return "a text from `allocator`, which the caller frees"
*>
fn String to_file_name(Allocator allocator, String text)
{
    String name = text.copy(allocator);
    foreach (&c : name)
    {
        if (*c < ' ' || @ok(FORBIDDEN_IN_FILE_NAME.index_of_char(*c))) *c = '_';
    }
    return name;
}
