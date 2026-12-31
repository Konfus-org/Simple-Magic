<* What a person reads when a shader does not compile: each mistake with the file and the line that the person wrote. *>
module filament::shaders;
import std::collections::list, magic;

// --- Types ---

<* A log sink that keeps the lines as a text, for a caller of `try_translate` that must give them to someone. *>
struct Messages (debug::LogSink)
{
    DString text; // One line for each message.
}

// --- Public API ---

<*
 @param [&inout] self
 @param [&in] line
*>
fn void Messages.write(&self, debug::Line* line) @dynamic
{
    if (line.line) self.text.appendf("%s:%d: %s\n", line.file, line.line, line.message);
    if (!line.line) self.text.appendf("%s: %s\n", line.file, line.message);
}

<*
 Gives the mistakes in the output of the compiler of Filament, which names a file only by its number:

     ERROR: 0:12: 'colour' : no such field in structure

 @param material : "what `try_translate` gave"
 @param path : "of the shader"
 @return "one line for each mistake, or all of `output` if it names no line; owned by the caller"
*>
fn String explain(Allocator allocator, String material, String path, String output) => @pool()
{
    const String MISTAKE = "ERROR: ";
    List{String} files;
    files.tinit();
    files.push(path);
    sz folder = (path.rindex_of("/") ?? -1) + 1;
    foreach (line : material.tsplit("\n"))
    {
        // `Translator.try_include` writes the names in the order of the numbers.
        if (!line.starts_with("// File ") || !line.ends_with(".")) continue;
        sz? name = line.index_of(" is ");
        if (try name) files.push(string::tformat("%s%s", path[:folder], line[name + 4..^2]));
    }

    DString text;
    text.tinit();
    foreach (line : output.tsplit("\n"))
    {
        if (!line.starts_with(MISTAKE)) continue;
        String[] parts = line[MISTAKE.len..].tsplit(":", 3);
        if (parts.len < 3) continue;
        uint? file = parts[0].to_uint();
        uint? number = parts[1].to_uint();
        if (catch file) continue;
        if (catch number) continue;
        String message = parts[2].trim();
        // The compiler says this after the mistake that stopped it.
        if (file >= files.len() || message.ends_with("compilation terminated")) continue;
        text.appendf("%s:%d: %s\n", files[(sz)file], number, message);
    }
    if (!text.len()) text.appendf("%s: %s\n", path, output.trim());
    return text.copy_str(allocator);
}
