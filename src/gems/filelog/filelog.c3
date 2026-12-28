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
    owner.log.open_file(&owner.files, &owner.clock, owner.dirs.root, owner.name);
}

<*
 @param [&inout] owner
 @param [&inout] state
*>
fn void on_unload(app::Application* owner, void** state) => owner.log.close_file();
