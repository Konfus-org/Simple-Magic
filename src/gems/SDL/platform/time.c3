<* The sleep through SDL. *>
module sdl_platform @private;
import sdl3, magic;

// --- Private API ---

<*
 The sleep of the standard library can wake up many milliseconds late on Windows, which breaks the frame cap.

 @param [&in] clock
*>
fn void sleep(platform::Clock* clock, chrono::Millis ms)
{
    if (ms > 0) sdl3::delay_ns((ulong)(ms * 1e6));
}
