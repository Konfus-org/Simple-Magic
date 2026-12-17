<*
 Engine logging. Logging is ambient: anything can log, with or without an
 app in hand, through the level macros, which write to the log in use (the
 app's, once it is open). The level macros are compiled out entirely when
 their level is disabled:

   features MAGIC_LOG_DEBUG / MAGIC_LOG_TRACE  turn on debug / trace (and debug)
   feature  MAGIC_LOG_QUIET                    turns off info and warn
*>
module magic::log;
import std::io, std::collections::list, magic::memory, magic::image;

enum LogLevel : char
{
	TRACE,
	DEBUG,
	INFO,
	WARN,
	ERROR,
	FATAL,
}

alias Logger = fn void(LogLevel level, String file, int line, String message);

$featdef MAGIC_LOG_TRACE;
$featdef MAGIC_LOG_DEBUG;
$featdef MAGIC_LOG_QUIET;

const bool TRACE_ENABLED = $feat(MAGIC_LOG_TRACE);
const bool DEBUG_ENABLED = TRACE_ENABLED || $feat(MAGIC_LOG_DEBUG);
const bool INFO_ENABLED = !$feat(MAGIC_LOG_QUIET);
const bool WARN_ENABLED = !$feat(MAGIC_LOG_QUIET);

<*
 Where log lines go: every registered Logger, in registration order. With none
 registered, lines go to stdout, so an engine with no logging gem is never
 silent. The app owns one; the level macros write to the log in use.
*>
struct Log
{
	List{Logger} loggers;
}

Log* active @private;

<* The log the level macros write to. A gem's copy of this module is bound to the host's. *>
fn Log* current() => active;

<* @param [inout] log : "where the level macros write from now on; null silences them" *>
fn void use(Log* log) => active = log;

<* @param [&inout] self *>
fn void Log.init(&self) => self.loggers.init(memory::allocator(LOGGING), 0);

<* @param [&inout] self *>
fn void Log.free(&self) => self.loggers.free();

<*
 @param [&inout] self
 @require [logger] logger != null : "Tried to register a null logger"
*>
fn void Log.register(&self, Logger logger) => self.loggers.push(logger);

<*
 Unordered: the last logger takes the removed one's place.

 @param [&inout] self
*>
fn void Log.unregister(&self, Logger logger)
{
	foreach (i, registered : self.loggers)
	{
		if (registered != logger) continue;
		self.loggers.remove_unordered_at(i);
		return;
	}
}

<*
 Drop every logger whose code lies in the image based at `base`.

 @param [&inout] self
 @return "how many were dropped"
*>
fn sz Log.forget_image(&self, void* base)
{
	return self.loggers.remove_using_test(fn (logger, context) => image::in_image((void*)*logger, context), &base);
}

<*
 Format and dispatch a line. Prefer the level macros, which fill in the call
 site and compile away when their level is off.

 @param [&in] self
 @param [in] args
*>
fn void Log.write(&self, LogLevel level, String file, int line, String fmt, any[] args) => @pool()
{
	String message = string::tformat(fmt, ...args);
	if (self.loggers.is_empty())
	{
		io::printfn("[%s] %s:%d: %s", level, file, line, message);
		(void)io::stdout().flush();
		return;
	}
	foreach (logger : self.loggers) logger(level, file, line, message);
}

<*
 What the level macros expand to: a line for the log in use, if there is one.

 @param [in] args
*>
fn void write(LogLevel level, String file, int line, String fmt, any[] args)
{
	if (active) active.write(level, file, line, fmt, args);
}

<* Log at an explicit level and call site, for messages relayed from elsewhere. *>
macro void at(LogLevel level, String file, int line, String fmt, args...) @format(3)
	=> write(level, file, line, fmt, args);

macro void trace(String fmt, args...) @format(0)
{
	$if TRACE_ENABLED: write(TRACE, $$FILE, $$LINE, fmt, args); $endif
}

macro void debug(String fmt, args...) @format(0)
{
	$if DEBUG_ENABLED: write(DEBUG, $$FILE, $$LINE, fmt, args); $endif
}

macro void info(String fmt, args...) @format(0)
{
	$if INFO_ENABLED: write(INFO, $$FILE, $$LINE, fmt, args); $endif
}

macro void warn(String fmt, args...) @format(0)
{
	$if WARN_ENABLED: write(WARN, $$FILE, $$LINE, fmt, args); $endif
}

macro void error(String fmt, args...) @format(0) => write(ERROR, $$FILE, $$LINE, fmt, args);
macro void fatal(String fmt, args...) @format(0) => write(FATAL, $$FILE, $$LINE, fmt, args);

<*
 Asserts `#condition`, reporting through the log at FATAL (so a file logger
 hears it too) before aborting. Compiled out of builds without safety checks,
 like the C engine's MG_ASSERT -- condition and all, so it must not have side
 effects.
*>
macro void @check(#condition, String fmt = "", args...)
{
	$if env::COMPILER_SAFE_MODE:
		if (!#condition)
		{
			@pool()
			{
				fatal("Assertion failed: %s: %s", $stringify(#condition), string::tformat(fmt, ...args));
			};
			abort("Assertion failed: %s", $stringify(#condition));
		}
	$endif
}
