<* The log of the engine. *>
module magic::debug;
import std::collections::list, magic;

<* @param [in] context : "the value that the logger was registered with" *>
alias Logger = fn void(void* context, debug::Level level, String file, int line, String message);

struct Sink @private
{
    debug::Logger logger;
    void* context;
}

<* The log file and the loggers that get each log line, or stdout if there are none. *>
struct Log
{
    List{debug::Sink} sinks;
    debug::LogFile* file; // Owned. Null while no file is open.
}

<* @param [&inout] self *>
fn void Log.init(&self, Allocator allocator)
{
    *self = {};
    self.sinks.init(allocator, 0);
}

<* @param [&inout] self *>
fn void Log.free(&self)
{
    self.close_file();
    self.sinks.free();
}

<*
 Writes each later line to the console and to `<root>/logs/<app_name>_<date>.log`. Closes the file that was open.
 The filelog gem calls this for the log of the app, so a program that has the gem does not.
 The file stays open when that gem unloads, so that the leak report of the app goes to the file.

 @param [&inout] self
 @param [&in] files
 @param [&in] clock
 @param root : "the folder that holds `logs`; the log copies it"
 @param app_name : "the log copies it"
*>
fn void Log.open_file(&self, platform::Files* files, platform::Clock* clock, String root, String app_name)
{
    self.close_file();
    Allocator allocator = self.sinks.allocator;
    self.file = alloc::new(allocator, debug::LogFile);
    self.file.init(allocator, files, clock, root, app_name);
}

<*
 Does nothing if no file is open.

 @param [&inout] self
*>
fn void Log.close_file(&self)
{
    if (!self.file) return;
    self.file.free();
    alloc::free(self.sinks.allocator, self.file);
    self.file = null;
}

<*
 @param [&inout] self
 @param [in] context : "given to the logger with each line"
 @require logger != null : "Tried to register a null logger"
*>
fn void Log.register(&self, debug::Logger logger, void* context = null) => self.sinks.push({ logger, context });

<*
 @param [&inout] self
 @return "the context that the logger was registered with; null if it was not registered"
*>
fn void* Log.unregister(&self, debug::Logger logger)
{
    foreach (i, sink : self.sinks)
    {
        if (sink.logger != logger) continue;
        self.sinks.remove_at(i);
        return sink.context;
    }
    return null;
}

<*
 Removes each logger whose code is in `library`.

 @param [&inout] self
 @param [&inout] libraries
 @param [in] library : "a result of `Libraries.library_of`"
 @return "the number of loggers that it removed"
*>
fn sz Log.forget_library(&self, platform::Libraries* libraries, void* library)
{
    sz dropped = 0;
    foreach_r (i, sink : self.sinks)
    {
        if (!libraries.has_address(library, (void*)sink.logger)) continue;
        self.sinks.remove_at(i);
        dropped++;
    }
    return dropped;
}

<*
 Formats one line and gives it to the file and to each logger.

 @param [&in] self
 @param [in] args
*>
fn void Log.write(&self, debug::Level level, String file, int line, String fmt, any[] args) => @pool()
{
    String message = string::tformat(fmt, ...args);
    if (self.file) self.file.write(level, file, line, message);
    if (!self.file && self.sinks.is_empty())
    {
        platform::write_console(string::tformat("[%s] %s:%d: %s\n", level, file, line, message));
        return;
    }
    foreach (sink : self.sinks) sink.logger(sink.context, level, file, line, message);
}

<*
 Logs a line with a given level, file and line, for a message that comes from a different log.

 @param [&in] self
*>
macro void Log.at(
    &self,
    debug::Level level,
    String file,
    int line,
    String fmt,
    args...
) => self.write(level, file, line, fmt, args);

<* @param [&in] self *>
macro void Log.trace(&self, String fmt, args...)
{
    $if TRACE_ENABLED:
        self.write(TRACE, $$FILE, $$LINE, fmt, args);
    $endif
}

<* @param [&in] self *>
macro void Log.debug(&self, String fmt, args...)
{
    $if DEBUG_ENABLED:
        self.write(DEBUG, $$FILE, $$LINE, fmt, args);
    $endif
}

<* @param [&in] self *>
macro void Log.info(&self, String fmt, args...)
{
    $if INFO_ENABLED:
        self.write(INFO, $$FILE, $$LINE, fmt, args);
    $endif
}

<* @param [&in] self *>
macro void Log.warn(&self, String fmt, args...)
{
    $if WARN_ENABLED:
        self.write(WARN, $$FILE, $$LINE, fmt, args);
    $endif
}

<* @param [&in] self *>
macro void Log.error(&self, String fmt, args...) => self.write(ERROR, $$FILE, $$LINE, fmt, args);

<* @param [&in] self *>
macro void Log.fatal(&self, String fmt, args...) => self.write(FATAL, $$FILE, $$LINE, fmt, args);
