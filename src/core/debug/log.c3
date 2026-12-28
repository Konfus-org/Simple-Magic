<* The log of the engine. *>
module magic::debug;
import std::io, std::collections::list, magic;

<* @param [in] context : "the value that the logger was registered with" *>
alias Logger = fn void(void* context, Level level, String file, int line, String message);

struct Sink @private
{
    Logger logger;
    void* context;
}

<* The loggers that get each log line, or stdout if there is no logger. *>
struct Log
{
    List{Sink} sinks;
}

<* @param [&inout] self *>
fn void Log.init(&self, Allocator allocator) => self.sinks.init(allocator, 0);

<* @param [&inout] self *>
fn void Log.free(&self) => self.sinks.free();

<*
 @param [&inout] self
 @param [in] context : "given to the logger with each line"
 @require logger != null : "Tried to register a null logger"
*>
fn void Log.register(&self, Logger logger, void* context = null) => self.sinks.push({ logger, context });

<*
 @param [&inout] self
 @return "the context that the logger was registered with; null if it was not registered"
*>
fn void* Log.unregister(&self, Logger logger)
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
fn sz Log.forget_library(&self, Libraries* libraries, void* library)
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
 Formats one line and gives it to each logger.

 @param [&in] self
 @param [in] args
*>
fn void Log.write(&self, Level level, String file, int line, String fmt, any[] args) => @pool()
{
    String message = string::tformat(fmt, ...args);
    if (self.sinks.is_empty())
    {
        io::printfn("[%s] %s:%d: %s", level, file, line, message);
        (void)io::stdout().flush();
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
    Level level,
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

<*
 Logs a FATAL line and aborts if `#condition` is false, in a build with safety checks.

 @param [&in] self
*>
macro void Log.@check(&self, #condition, String fmt = "", args...)
{
    // A build with no safety checks does not compile the condition, so it must have no side effect.
    $if env::COMPILER_SAFE_MODE:
        if (!#condition)
        {
            @pool()
            {
                self.fatal("Assertion failed: %s: %s", $stringify(#condition), string::tformat(fmt, ...args));
            };
            abort("Assertion failed: %s", $stringify(#condition));
        }
    $endif
}
