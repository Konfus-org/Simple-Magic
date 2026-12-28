<*
 A gem to copy: change the name of the module, fill in `describe`, and delete the hook or the command if the gem
 does not use it.
*>
module template;
import magic;

// --- Constants and faults ---

<*
 A command of the gem. `--hello` runs it in the first frame, and `owner.commands.queue.push("hello", ...)` runs it at
 a later time.
*>
const cli::Command HELLO @private = {
    .name = "hello",
    .desc = "Log a line from the template gem: --hello [name]",
    .action = &hello,
};

// --- Public API ---

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    // `gems::describe` also takes `requires`, `implements`, `state` and `reload` (src/core/gems/desc.c3).
    return gems::describe(
        desc,
        abi,
        "template",
        "1.0",
        "What this gem is for, in one line.",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load }
    );
}

// --- Methods and internal helpers ---

module template @private;
import magic;

<*
 To keep a state, describe its type with `state: gems::@state(<type>)`. The engine then has it in `gem.state`.

 @param [&inout] gem
*>
fn void on_load(gems::Gem* gem)
{
    // Register with `gem`, not with `gem.owner`: the engine then removes the command when the gem unloads.
    gem.register_command(HELLO);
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
