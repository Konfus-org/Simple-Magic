<*
 Engine logging. A `Log` is handed to whatever logs: the app owns one
 (`app.log`), and everything it opens is given it.

   app.log.info("Loaded %d gems.", count);

 The level macros are compiled out entirely when their level is disabled:

   features MAGIC_LOG_DEBUG / MAGIC_LOG_TRACE  turn on debug / trace (and debug)
   feature  MAGIC_LOG_QUIET                    turns off info and warn
*>
module magic::log;
import std::io, std::collections::list, magic;

<* @param context : "what the logger was registered with" *>
alias Logger = fn void(void* context, Level level, String file, int line, String message);

struct Sink @private
{
    Logger logger;
    void* context;
}

<*
 Where log lines go: every registered Logger, in registration order. With none
 registered, lines go to stdout, so an engine with no logging gem is never
 silent.
*>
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
 @param context : "handed back to the logger with every line"
 @require [logger] logger != null : "Tried to register a null logger"
*>
fn void Log.register(&self, Logger logger, void* context = null) => self.sinks.push({ logger, context });

<*
 The loggers after it move up, keeping their registration order.

 @param [&inout] self
 @return "the context it was registered with; null if it was not registered"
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
 Drop every logger whose code lies in `library`, as `platform` tells it.

 @param [&inout] self
 @param [&inout] platform
 @return "how many were dropped"
*>
fn sz Log.forget_library(&self, Platform* platform, void* library)
{
    sz dropped = 0;
    foreach_r (i, sink : self.sinks)
    {
        if (!platform.library_holds(library, (void*)sink.logger)) continue;
        self.sinks.remove_at(i);
        dropped++;
    }
    return dropped;
}

<*
 Format and dispatch a line. Prefer the level macros, which fill in the call
 site and compile away when their level is off.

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

<* Log at an explicit level and call site, for messages relayed from elsewhere. *>
macro void Log.at(&self, Level level, String file, int line, String fmt, args...)
    => self.write(level, file, line, fmt, args);

macro void Log.trace(&self, String fmt, args...)
{
    $if TRACE_ENABLED: self.write(TRACE, $$FILE, $$LINE, fmt, args); $endif
}

macro void Log.debug(&self, String fmt, args...)
{
    $if DEBUG_ENABLED: self.write(DEBUG, $$FILE, $$LINE, fmt, args); $endif
}

macro void Log.info(&self, String fmt, args...)
{
    $if INFO_ENABLED: self.write(INFO, $$FILE, $$LINE, fmt, args); $endif
}

macro void Log.warn(&self, String fmt, args...)
{
    $if WARN_ENABLED: self.write(WARN, $$FILE, $$LINE, fmt, args); $endif
}

macro void Log.error(&self, String fmt, args...) => self.write(ERROR, $$FILE, $$LINE, fmt, args);

macro void Log.fatal(&self, String fmt, args...) => self.write(FATAL, $$FILE, $$LINE, fmt, args);

<*
 Asserts `#condition`, reporting through the log at FATAL (so a file logger
 hears it too) before aborting. Compiled out of builds without safety checks
 -- condition and all, so it must not have side effects.
*>
macro void Log.@check(&self, #condition, String fmt = "", args...)
{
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
