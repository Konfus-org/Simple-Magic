<* The sink that writes to the console. *>
module magic::debug;
import magic;

// --- Types ---

struct ConsoleSink (debug::LogSink)
{
    platform::Clock* clock; // Not owned.
}

// --- Public API ---

<*
 @param [&in] self
 @param [&in] line
*>
fn void ConsoleSink.write(&self, debug::Line* line) @dynamic => @pool()
{
    platform::write_console(line.format(tmem, self.clock.datetime()));
}
