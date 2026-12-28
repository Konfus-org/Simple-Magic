<*
 A gem to copy: change the name of the module, fill in `describe`, and delete a hook or a command that the gem
 does not use.
*>
module template;
import magic;

<*
 A command of the gem. `--hello` runs it in the first frame, and `owner.commands.queue.push("hello", ...)` runs it at
 a later time.
*>
const commands::Command HELLO @private = {
    .name = "hello",
    .help = "Log a line from the template gem: --hello [name]",
    .run = &hello,
};

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    // `gems::describe` also takes `requires`, `implements` and `reload` (src/core/gems/desc.c3).
    return gems::describe(
        desc,
        abi,
        "template",
        "1.0",
        "What this gem is for, in one line.",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload }
    );
}

module template @private;
import magic;

<*
 @param [&inout] owner
 @param [&inout] state : "keep the state of the gem here, allocated from `owner.memory`"
*>
fn void on_load(app::Application* owner, void** state)
{
    owner.commands.registry.register(HELLO);
}

<*
 @param [&inout] owner : "remove each thing that `on_load` registered, because a hot reload runs the two hooks"
 @param [&inout] state
*>
fn void on_unload(app::Application* owner, void** state)
{
    owner.commands.registry.unregister(HELLO.name);
}

<*
 @param [in] context
 @param [&inout] app
 @param [in] args : "the name to greet, if there is one"
*>
fn void hello(void* context, app::Application* app, String[] args)
{
    app.log.info("Hello, %s, from the template gem.", args.len ? args[0] : "world");
}
