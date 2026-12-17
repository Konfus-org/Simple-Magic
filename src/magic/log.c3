<*
 Engine logging.

 Messages go to every registered Logger, in registration order. With none
 registered, the log writes to stdout itself, so an engine with no logging gem
 is never silent. The level macros are compiled out entirely when their level
 is disabled:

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

struct Log
{
	List{Logger} loggers;
}

Log* active @private;

<* @param [&inout] self *>
fn void Log.init(&self) => self.loggers.init(memory::allocator(LOGGING), 0);
<* @param [&inout] self *>
fn void Log.free(&self) => self.loggers.free();

<*
 Dispatch through `log` from now on; null silences logging.

 @param [inout] log : "the log to write to; null silences logging"
*>
fn void use(Log* log) => active = log;
fn Log* current() => active;

<*
 @require [logger] logger != null : "Tried to register a null logger"
 @require active != null : "Tried to register a logger with no log in use"
*>
fn void register(Logger logger)
{
	active.loggers.push(logger);
}

<*
 Unordered: the last logger takes the removed one's place.

 @require [logger] logger != null : "Tried to unregister a null logger"
*>
fn void unregister(Logger logger)
{
	if (!active) return;
	foreach (i, registered : active.loggers)
	{
		if (registered != logger) continue;
		active.loggers.remove_unordered_at(i);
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
 Format and dispatch a message. Prefer the level macros, which fill in the
 call site and compile away when their level is off.

 @param [in] args
*>
fn void write(LogLevel level, String file, int line, String fmt, any[] args)
{
	if (!active) return;
	@pool()
	{
		String message = string::tformat(fmt, ...args);
		if (active.loggers.is_empty())
		{
			write_stdout(level, file, line, message);
			return;
		}
		foreach (logger : active.loggers) logger(level, file, line, message);
	};
}

<* The writer an empty log falls back to. Flushed every line. *>
fn void write_stdout(LogLevel level, String file, int line, String message)
{
	io::printfn("[%s] %s:%d: %s", level, file, line, message);
	(void)io::stdout().flush();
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
