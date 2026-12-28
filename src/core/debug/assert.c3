<* The assertions of the engine, which a build with no safety checks leaves out. *>
module magic::debug;
import magic;

// --- Public API ---

<*
 Logs a FATAL line and aborts if `#condition` is false, in a build with safety checks.

 @param [&in] log
*>
macro void @assert_true(debug::Log* log, #condition, String fmt = "", args...)
{
    // A build with no safety checks does not compile the condition, so it must have no side effect.
    $if env::COMPILER_SAFE_MODE:
        if (!#condition)
        {
            fail_assertion(log, $stringify(#condition) +++ " is not true", fmt, ...args);
        }
    $endif
}

<*
 Logs a FATAL line and aborts if `#condition` is true, in a build with safety checks.

 @param [&in] log
*>
macro void @assert_false(debug::Log* log, #condition, String fmt = "", args...)
{
    // A build with no safety checks does not compile the condition, so it must have no side effect.
    $if env::COMPILER_SAFE_MODE:
        if (#condition)
        {
            fail_assertion(log, $stringify(#condition) +++ " is not false", fmt, ...args);
        }
    $endif
}

// --- Methods and internal helpers ---

module magic::debug @private;
import magic;

<* @param [&in] log *>
macro void fail_assertion(debug::Log* log, String $claim, String fmt, args...)
{
    @pool()
    {
        log.fatal("Assertion failed: %s: %s", $claim, string::tformat(fmt, ...args));
    };
    abort("Assertion failed: %s", $claim);
}
