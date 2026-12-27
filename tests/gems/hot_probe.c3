<*
 A gem for the reload unit tests (tests/unit/gems). It reports its hooks in
 the log, carries a note across a hot reload, and leaves an event listener
 registered on purpose, so the loader's sweep has something to drop.
*>
module hot_probe;
import std::collections::list, magic;

const String NOTE = "carried";

<*
 Says so when it hears, so a test can tell how many of these are registered.

 @param [&in] evt
*>
fn bool forgotten_listener(void* listener, void* sender, Event* evt)
{
	log::info("hot_probe: heard %s", evt.code);
	return false;
}

<* @param [&inout] owner *>
fn void on_load(App* owner)
{
	log::info("hot_probe: loaded");
	// Never unlistened: on purpose, for the sweep.
	owner.events.listen(WINDOW_RESIZED, null, &forgotten_listener);
}

<* @param [&in] owner *>
fn void on_unload(App* owner) => log::info("hot_probe: unloaded");

<*
 @param [&in] owner
 @param [&inout] state
*>
fn void on_reload(App* owner, List{char}* state) => state.push_all(NOTE);

<*
 @param [&in] owner
 @param [&inout] state
*>
fn void on_reloaded(App* owner, List{char}* state)
{
	log::info("hot_probe: reloaded with '%s'", (String)state.array_view());
}

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "hot_probe", "1.0", "Reload test probe: hot", "Jeremy Hummel",
		hooks: {
			.on_load = &on_load,
			.on_unload = &on_unload,
			.on_reload = &on_reload,
			.on_reloaded = &on_reloaded,
		});
	return &desc;
}
