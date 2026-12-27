<*
 A gem to copy from: rename the module, fill in describe(), delete any hook
 the gem does not need.

 A hot reload runs on_unload, then the new library's on_load: undo in
 on_unload everything on_load registered. What the gem keeps between calls
 goes in `*state`, allocated from `owner.memory`. A gem that
 cannot be swapped while the app runs says `reload: WARM`, and reloading it
 restarts the whole app instead.
*>
module template;
import magic;

<* @param [&in] owner *>
fn void on_load(App* owner, void** state)
{
    // TODO
}

<* @param [&in] owner *>
fn void on_unload(App* owner, void** state)
{
    // TODO
}

fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(desc, abi, "template", "1.0", "What this gem is for, in one line.", "Jeremy Hummel",
        // requires: { "SDL_base" },
        hooks: {
            .on_load = &on_load,
            .on_unload = &on_unload,
        },
        // implements: gems::@implements((platform::Api){ .setup = &my_setup }),
        // reload: WARM,
    );
}
