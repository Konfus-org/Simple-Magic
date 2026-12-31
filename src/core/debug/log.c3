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

     app.log.register_sink(&error_count);
*>
interface LogSink
{
    <*
     It must not register or unregister a sink.

     @param [&in] line
    *>
    fn void write(debug::Line* line);
}

<*
 The sinks that get each log line. Before `init` the lines wait in the log, so a part that starts earlier can log too.
 Do not copy it after the init, because `sinks` points at its console and file.
*>
struct Log
{
    List{debug::LogSink} sinks; // The log does not own the ones of `register_sink`.
    List{debug::Line} queue; // The lines from before the init. Owned, with their texts.
    debug::ConsoleSink console;
    debug::FileSink file;
    bool is_open; // The sinks get a line immediately.
}

// --- Public API ---

<*
 Adds the console and the file `<root>/logs/<app name>_<date>.log`, then gives each sink the lines that wait. Copies
 the names.

 @param [&inout] self
 @param [&in] files : "must stay in memory until the log is free"
 @param [&in] clock : "must stay in memory until the log is free"
 @param root : "the folder that holds `logs`"
*>
fn void Log.init(&self, platform::FileSystem* files, platform::Clock* clock, String root, String app_name)
{
    self.console = { .clock = clock };
    self.register_sink(&self.console);
    self.file.init(mem, self, files, clock, root, app_name);
    self.register_sink(&self.file);

    self.is_open = true;
    foreach (&line : self.queue) self.write(line);
    self.free_queue();
}

<* @param [&inout] self *>
fn void Log.free(&self)
{
    self.sinks.free();
    self.free_queue();
    self.file.free();
}

<*
 Gives each later line to `sink`, after the sinks before it. Before the init, `sink` also gets the lines that wait. A
 gem calls `Gem.register_log_sink`.

 @param [&inout] self
 @param sink : "must stay in memory until `unregister_sink`, or until the log is free"
 @require sink != null : "Tried to register a null sink"
*>
fn void Log.register_sink(&self, debug::LogSink sink)
{
    // On the heap and not in the ledger, so that the log can report the leaks after all else is free.
    if (!self.sinks.is_initialized()) self.sinks.init(mem, 0);
    self.sinks.push(sink);
}

<*
 Does nothing if the log does not have `sink`.

 @param [&inout] self
*>
fn void Log.unregister_sink(&self, debug::LogSink sink)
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

 @param [&inout] self
*>
fn void Log.at(&self, debug::Level level, String file, int line, String fmt, args...) => @pool()
{
    debug::Line made = { level, file, line, string::tformat(fmt, ...args) };
    if (self.is_open)
    {
        self.write(&made);
        return;
    }
    made.file = file.copy(mem);
    made.message = made.message.copy(mem);
    if (!self.queue.is_initialized()) self.queue.init(mem, 0);
    self.queue.push(made);
    // The process can stop after this line, and then no init gives the lines to the sinks.
    if (level == FATAL) platform::write_console(self.waiting_text(tmem));
}

<*
 Gives the text of the lines that wait for the init. It has no times, because the log has no clock before the init.

 @param [&in] self
 @return "owned by the caller"
*>
fn String Log.waiting_text(&self, Allocator allocator) => @pool()
{
    DString text;
    text.init(tmem);
    foreach (line : self.queue) text.appendf("[%s] %s:%d: %s\n", line.level, line.file, line.line, line.message);
    return text.copy_str(allocator);
}

<* @param [&inout] self *>
macro void Log.trace(&self, String fmt, args...)
{
    $if build::LOG_TRACE:
        self.at(TRACE, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&inout] self *>
macro void Log.verbose(&self, String fmt, args...)
{
    $if build::LOG_VERBOSE:
        self.at(VERBOSE, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&inout] self *>
macro void Log.debug(&self, String fmt, args...)
{
    $if build::LOG_DEBUG:
        self.at(DEBUG, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&inout] self *>
macro void Log.info(&self, String fmt, args...)
{
    $if build::LOG_INFO:
        self.at(INFO, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&inout] self *>
macro void Log.warn(&self, String fmt, args...)
{
    $if build::LOG_WARN:
        self.at(WARN, $$FILE, $$LINE, fmt, ...args);
    $endif
}

<* @param [&inout] self *>
macro void Log.error(&self, String fmt, args...) => self.at(ERROR, $$FILE, $$LINE, fmt, ...args);

<* @param [&inout] self *>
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

// --- Private API ---

module magic::debug @private;
import magic;

<*
 @param [&in] self
 @param [&in] line
*>
fn void Log.write(&self, debug::Line* line)
{
    foreach (sink : self.sinks) sink.write(line);
}

<* @param [&inout] self *>
fn void Log.free_queue(&self)
{
    foreach (line : self.queue)
    {
        line.file.free(mem);
        line.message.free(mem);
    }
    self.queue.free();
}
