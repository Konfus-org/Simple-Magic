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

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    gem.owner.log.open_file(&gem.owner.files, &gem.owner.clock, gem.owner.dirs.root, gem.owner.name);
}

<* @param [&inout] gem *>
fn void on_unload(gems::Gem* gem) => gem.owner.log.close_file();
