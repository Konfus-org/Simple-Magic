<* The levels of the log, and the levels that a build keeps. *>
module magic::debug;

// --- Constants and faults ---

$featdef MAGIC_LOG_TRACE;

$featdef MAGIC_LOG_DEBUG;

$featdef MAGIC_LOG_QUIET;

const bool TRACE_ENABLED = $feat(MAGIC_LOG_TRACE);

const bool DEBUG_ENABLED = TRACE_ENABLED || $feat(MAGIC_LOG_DEBUG);

const bool INFO_ENABLED = !$feat(MAGIC_LOG_QUIET);

const bool WARN_ENABLED = !$feat(MAGIC_LOG_QUIET);

// --- Types ---

<* How important a log line is. *>
enum Level : char
{
    TRACE,
    DEBUG,
    INFO,
    WARN,
    ERROR,
    FATAL,
}
