<*
 A gem for the loader unit tests (tests/unit/gems) that requires hot_probe:
 it only loads alongside it, and reloading hot_probe while it is loaded
 restarts the app.
*>
module dependent_probe;
import magic;

<* @param [&in] owner *>
fn void on_load(App* owner) => log::info("dependent_probe: loaded");

<* @param [&in] owner *>
fn void on_unload(App* owner) => log::info("dependent_probe: unloaded");

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "dependent_probe", "1.0", "Loader test probe: requires hot_probe", "Jeremy Hummel",
		requires: { "hot_probe" },
		hooks: { .on_load = &on_load, .on_unload = &on_unload });
	return &desc;
}
