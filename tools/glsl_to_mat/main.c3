<*
 Makes a material definition of Filament, for `matc`, from a shader of Magic. The `deps.sh` of the filament gem runs it.

     glsl_to_mat water.glsl water.mat
*>
module glsl_to_mat;
import magic, filament::shaders;

// --- Public API ---

fn int main(String[] args)
{
    platform::Clock clock = { .api = platform::CLOCK_DEFAULTS };
    platform::FileSystem files = { .api = platform::FILE_SYSTEM_DEFAULTS };
    debug::Log log = { .console = { .clock = &clock }, .is_open = true }; // Not `init`, because a tool has no log file.
    defer log.free();
    log.register_sink(&log.console);
    if (args.len != 3)
    {
        log.error("glsl_to_mat needs a shader and the file to write.");
        return 1;
    }

    String? material = shaders::try_translate(mem, &files, &log, args[1]);
    if (catch material) return 1;
    defer material.free(mem);
    files.delete_file(args[2]); // A write goes to the end of the file.
    if (!files.write_file(args[2], material))
    {
        log.error("Cannot write '%s'.", args[2]);
        return 1;
    }
    return 0;
}
