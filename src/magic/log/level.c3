<* How much a message matters, and which levels a build keeps. *>
module magic::log;

enum Level : char
{
    TRACE,
    DEBUG,
    INFO,
    WARN,
    ERROR,
    FATAL,
}

$featdef MAGIC_LOG_TRACE;

$featdef MAGIC_LOG_DEBUG;

$featdef MAGIC_LOG_QUIET;

const bool TRACE_ENABLED = $feat(MAGIC_LOG_TRACE);

const bool DEBUG_ENABLED = TRACE_ENABLED || $feat(MAGIC_LOG_DEBUG);

const bool INFO_ENABLED = !$feat(MAGIC_LOG_QUIET);

const bool WARN_ENABLED = !$feat(MAGIC_LOG_QUIET);
