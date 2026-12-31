<*
 Prepares the assets of an app in the build, with the gems beside this program: each file whose loader has a `prepare`
 gets the data that it makes. `build.sh` runs it on the copy of the assets.

     magic-build <folder of the assets> <folder of the cache> <version of the gems> [file for the list]

 With the fourth argument, a file that the cache does not have stays as it is, for a running app to prepare. The list
 names each of them.
*>
module magic_build;
import magic;

// --- Public API ---

fn int main(String[] args)
{
    if (args.len != 4 && args.len != 5) return 2; // Only `build.sh` runs it.
    String program = args[0];
    foreach (i, c : program) if (c == '\\') program[i] = '/';
    String root = program[:(program.rindex_of_char('/') ?? 0)] ?: ".";
    String gems = string::format(mem, "%s/Gems", root);
    defer gems.free(mem);

    app::Application app;
    app.open(args[:1], { .name = "magic-build", .dirs = { root, gems, args[1] }, .headless = true });
    defer app.close();
    Preparer preparer = { .assets = &app.assets, .folder = args[1], .cache = args[2], .version = args[3] };
    return args.len == 5 ? (int)!preparer.list_changed(args[4]) : (int)!preparer.prepare_all();
}
