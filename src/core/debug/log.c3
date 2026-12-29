<* The log of the engine. *>
module magic::debug;
import std::collections::list, magic;

// --- Types ---

<* What a sink gets. It is gone when `write` returns, so copy what the sink keeps. *>
struct Line
{
    debug::Level level;
    String file; // Not owned.
    int line;
    String message; // Not owned.
}

<*
 A place that log lines go to, such as the console, a file or a window of an editor. The sink has its own data:

     struct ErrorCount (debug::LogSink) { usz errors; }

     fn void ErrorCount.write(&self, debug::Line* line) @dynamic { if (line.level == ERROR) self.errors++; }

     app.log.add_sink(&error_count);
*>
interface LogSink
{
    <*
     It must not add or remove a sink.

     @param [&in] line
    *>
    fn void write(debug::Line* line);
}

<* The sinks that get each log line. Do not copy it after the init, because `sinks` points at its console and file. *>
struct Log
{
    List{debug::LogSink} sinks; // The log does not own the ones of `add_sink`. With no sink, the lines go nowhere.
    debug::ConsoleSink console;
    debug::FileSink file;
}

// --- Public API ---

<*
 Starts the log with the console and the file `<root>/logs/<app name>_<date>.log`. Copies the names.

 @param [&inout] self
 @param [&in] files : "must stay in memory until the log is free"
 @param [&in] clock : "must stay in memory until the log is free"
 @param root : "the folder that holds `logs`"
*>
fn void Log.init(
    &self,
    Allocator allocator,
    platform::FileSystem* files,
    platform::Clock* clock,
    String root,
    String app_name)
{
    *self = { .console = { .clock = clock } };
    self.sinks.init(allocator, 0);
    self.add_sink(&self.console);
    self.file.init(allocator, self, files, clock, root, app_name);
    self.add_sink(&self.file);
}

<* @param [&inout] self *>
fn void Log.free(&self)
{
    self.sinks.free();
    self.file.free();
}

<*
 Gives each later line to `sink`, after the sinks before it. A gem calls `Gem.add_log_sink`.

 @param [&inout] self
 @param sink : "must stay in memory until `remove_sink`, or until the log is free"
 @require sink != null : "Tried to add a null sink"
*>
fn void Log.add_sink(&self, debug::LogSink sink) => self.sinks.push(sink);

<*
 Does nothing if the log does not have `sink`.

 @param [&inout] self
*>
fn void Log.remove_sink(&self, debug::LogSink sink)
{
    foreach (i, added : self.sinks)
    {
        // Also the type, because a sink can be the first field of a different sink.
        if (added.ptr != sink.ptr || added.type != sink.type) continue;
        self.sinks.remove_at(i);
        return;
    }
}

<*
 Formats one line and gives it to each sink. A message from a different log gives its own place.

 @param [&in] self
*>
fn void Log.at(&self, debug::Level level, String file, int line, String fmt, args...) => @pool()
{
    debug::Line made = { level, file, line, string::tformat(fmt, ...args) };
    foreach (sink : self.sinks) sink.write(&made);
}

<* @param [&in] self *>
macro void Log.trace(&self, String fmt, args...)
{
    $if TRACE_ENABLED:
        self.at(TRACE, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&in] self *>
macro void Log.verbose(&self, String fmt, args...)
{
    $if VERBOSE_ENABLED:
        self.at(VERBOSE, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&in] self *>
macro void Log.debug(&self, String fmt, args...)
{
    $if DEBUG_ENABLED:
        self.at(DEBUG, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&in] self *>
macro void Log.info(&self, String fmt, args...)
{
    $if INFO_ENABLED:
        self.at(INFO, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&in] self *>
macro void Log.warn(&self, String fmt, args...)
{
    $if WARN_ENABLED:
        self.at(WARN, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&in] self *>
macro void Log.error(&self, String fmt, args...) => self.at(ERROR, $$FILE, $$LINE, fmt, ...args);

<* @param [&in] self *>
macro void Log.fatal(&self, String fmt, args...) => self.at(FATAL, $$FILE, $$LINE, fmt, ...args);

<*
 Gives the text that the sinks of the engine write.

 @param [&in] self
 @return "owned by the caller"
*>
fn String Line.format(&self, Allocator allocator, chrono::DateTime now) => string::format(
    allocator,
    "[%04d-%02d-%02d %02d:%02d:%02d.%03d] [%s] %s:%d: %s\n",
    now.year,
    now.month,
    now.day,
    now.hour,
    now.minute,
    now.second,
    now.millisecond,
    self.level,
    self.file,
    self.line,
    self.message
);
