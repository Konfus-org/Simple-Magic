<* The levels of the log. `magic::build` has the ones that a build keeps. *>
module magic::debug;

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
