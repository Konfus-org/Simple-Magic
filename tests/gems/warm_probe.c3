<*
 A gem for the reload unit tests (tests/unit/gem_reload_test.c3) that cannot
 be swapped while the app runs: reloading it restarts the app.
*>
module warm_probe;
import magic;

<* @param [&in] owner *>
fn void on_load(App* owner) => log::info("warm_probe: loaded");

<* @param [&in] owner *>
fn void on_unload(App* owner) => log::info("warm_probe: unloaded");

fn void* describe() @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe("warm_probe", "1.0", "Reload test probe: warm", "Jeremy Hummel",
		hooks: { .on_load = &on_load, .on_unload = &on_unload },
		reload: WARM);
	return &desc;
}
