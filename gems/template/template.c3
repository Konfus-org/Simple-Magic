<* A gem to copy: change the name of the module, fill in `describe`, and delete a hook that the gem does not use. *>
module template;
import magic;

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    // `gems::describe` also takes `requires`, `implements` and `reload` (src/magic/gems/desc.c3).
    return gems::describe(desc, abi, "template", "1.0", "What this gem is for, in one line.", "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload });
}

module template @private;
import magic;

<*
 @param [&inout] owner
 @param [&inout] state : "keep the state of the gem here, allocated from `owner.memory`"
*>
fn void on_load(Application* owner, void** state)
{
}

<*
 @param [&inout] owner : "remove each thing that `on_load` registered, because a hot reload runs the two hooks"
 @param [&inout] state
*>
fn void on_unload(Application* owner, void** state)
{
}
