<* The console, for the log only. All other code writes to the log. *>
module magic::platform;
import std::io;

// --- Public API ---

<* Shows `text` at once, because an abort loses what stdout still holds. *>
fn void write_console(String text)
{
    io::print(text);
    (void)io::stdout().flush();
}
