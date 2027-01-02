<* What the build decides: its mode, and the parts of the engine that it keeps. *>
module magic::build;
import std::core::env;

// --- Constants and faults ---

// The flags of `c3c -D`. CONTRIBUTING.md says what each one does.

$featdef MAGIC_HOT_RELOAD;

$featdef MAGIC_LOG_TRACE;

$featdef MAGIC_LOG_VERBOSE;

$featdef MAGIC_LOG_DEBUG;

$featdef MAGIC_LOG_QUIET;

<* The build configuration in the title of the window. *>
const String MODE = env::COMPILER_OPT_LEVEL == O0 ? "Debug" : "Optimized";

<* True if the compiler adds its safety checks, which a release does not have. *>
const bool IS_CHECKED = env::COMPILER_SAFE_MODE;

<*
 True if a gem or an asset reloads when its file changes: with the compiler checks, or with the flag. A gem then loads
 from a copy, so that a build can write its file.
*>
const bool HOT_RELOAD = IS_CHECKED || $feat(MAGIC_HOT_RELOAD);

<* True if the app can bake its assets. A release never can, also with the flag of the reload. *>
const bool CAN_BAKE = IS_CHECKED;

// The levels of the log that the build keeps. It keeps ERROR and FATAL always.

const bool LOG_TRACE = $feat(MAGIC_LOG_TRACE);

const bool LOG_VERBOSE = LOG_TRACE || $feat(MAGIC_LOG_VERBOSE);

const bool LOG_DEBUG = LOG_VERBOSE || $feat(MAGIC_LOG_DEBUG);

const bool LOG_INFO = !$feat(MAGIC_LOG_QUIET);

const bool LOG_WARN = !$feat(MAGIC_LOG_QUIET);
