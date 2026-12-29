<* The levels of the log, and the levels that a build keeps. *>
module magic::debug;

// --- Constants and faults ---

$featdef MAGIC_LOG_TRACE;

$featdef MAGIC_LOG_VERBOSE;

$featdef MAGIC_LOG_DEBUG;

$featdef MAGIC_LOG_QUIET;

const bool TRACE_ENABLED = $feat(MAGIC_LOG_TRACE);

const bool VERBOSE_ENABLED = TRACE_ENABLED || $feat(MAGIC_LOG_VERBOSE);

const bool DEBUG_ENABLED = VERBOSE_ENABLED || $feat(MAGIC_LOG_DEBUG);

const bool INFO_ENABLED = !$feat(MAGIC_LOG_QUIET);

const bool WARN_ENABLED = !$feat(MAGIC_LOG_QUIET);

// --- Types ---

<* How important a log line is. *>
enum Level : char
{
    TRACE, // Each step of the engine, such as a line that repeats each frame.
    VERBOSE, // More detail about what an INFO line says.
    DEBUG, // A temporary line, while a person looks for a bug.
    INFO,
    WARN,
    ERROR,
    FATAL,
}
