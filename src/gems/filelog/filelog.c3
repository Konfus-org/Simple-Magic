<* A gem that logs to the console and to a file for each day, `<root>/logs/<app name>_<date>.log`. *>
module filelog;
import magic;

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "filelog",
        "1.0",
        "Console and file logging",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload }
    );
}

module filelog @private;
import magic;

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_load(app::Application* owner, void** state)
{
    Allocator allocator = owner.memory.allocator(LOGGING);
    debug::LogFile* log_file = alloc::new(allocator, debug::LogFile);
    log_file.init(allocator, &owner.files, &owner.clock, owner.dirs.root, owner.name);
    owner.log.register(&debug::write_to_file, log_file);
    *state = log_file;
}

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_unload(app::Application* owner, void** state)
{
    // The logger goes before its data is freed and before the engine closes this library.
    owner.log.unregister(&debug::write_to_file);
    Allocator allocator = owner.memory.allocator(LOGGING);
    debug::LogFile* log_file = *state;
    log_file.free();
    alloc::free(allocator, log_file);
    *state = null;
}
