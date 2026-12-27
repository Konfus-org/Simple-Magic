<*
 A gem to copy from: rename the module, fill in describe(), delete any hook
 the gem does not need.

 A hot reload runs on_reload, on_unload, then the new library's on_load and
 on_reloaded: undo in on_unload everything on_load registered. A gem that
 cannot be swapped while the app runs says `reload: WARM`, and reloading it
 restarts the whole app instead.
*>
module template;
import std::collections::list, magic;

<* @param [&in] owner *>
fn void on_load(App* owner)
{
	// TODO
}

<*
 @param [&in] owner
 @param [&inout] state
*>
fn void on_reload(App* owner, List{char}* state)
{
	// TODO: write what the new library needs to carry on into `state`.
}

<*
 @param [&in] owner
 @param [&inout] state
*>
fn void on_reloaded(App* owner, List{char}* state)
{
	// TODO: read it back.
}

<* @param [&in] owner *>
fn void on_unload(App* owner)
{
	// TODO
}

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "template", "1.0", "What this gem is for, in one line.", "Jeremy Hummel",
		// requires: { "SDL_base" },
		hooks: {
			.on_load = &on_load,
			.on_reload = &on_reload,
			.on_reloaded = &on_reloaded,
			.on_unload = &on_unload,
		},
		// implements: gems::@implements((platform::Api){ .setup = &my_setup }),
		// reload: WARM,
	);
	return &desc;
}
