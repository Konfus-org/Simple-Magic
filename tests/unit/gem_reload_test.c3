<*
 Reloading real gems: the probe gems in tests/gems, which build.sh builds into
 build/TestGems before the tests run.
*>
module magic::tests::gem_reload;
import magic, magic::tests::support;

const String PROBES = "build/TestGems";

<* The running test's `Heard`, while it listens. *>
Heard* listening;

fn void hear(LogLevel level, String file, int line, String message)
{
	if (listening) listening.add(message);
}

<* Registered in on_init, so every gem's on_load is heard. *>
fn void listen_to_log() => log::register(&hear);

<*
 The loaded gem called `name`, or null if it is not loaded.

 @param [&in] app
*>
fn Gem* find_gem(App* app, String name)
{
	foreach (gem : app.gems) if (gem && gem.desc.name == name) return gem;
	return null;
}

<* @param [&inout] heard : "where the log goes until it is freed" *>
fn App* open_with_probes(Heard* heard)
{
	heard.init();
	listening = heard;
	return app::open({ "app", "--dirs", ".", PROBES, "Assets" }, { .on_init = &listen_to_log });
}

fn void a_gem_hot_reloads_in_place() @test
{
	Heard heard;
	defer heard.free(); // Declared first, so it runs after the close.
	defer listening = null;
	App* app = open_with_probes(&heard);
	defer app::close(app);
	Gem* gem = find_gem(app, "hot_probe");
	if (!gem)
	{
		test::@check(false, "hot_probe is not in %s: build.sh builds it before the tests", PROBES);
		return;
	}

	test::eq(gems::reload(gem), ReloadKind.HOT);
	test::eq(app.state, AppState.RUNNING);
	test::eq(gem.desc.name, "hot_probe");
	// A hot reload is a full unload and load, with the state carried across.
	test::eq(heard.count("hot_probe: unloaded"), 1);
	test::eq(heard.count("hot_probe: loaded"), 2);
	test::eq(heard.count("hot_probe: reloaded with 'carried'"), 1);
	// The old image's forgotten listener was swept before it was unmapped,
	// and the loader named the gem; only the new image's listener is left.
	test::eq(heard.count("Gem 'hot_probe' left 1 callback(s) registered"), 1);
	test::eq(events::current().by_code[EventCode.WINDOW_RESIZED.ordinal].len(), 1);
}

fn void a_gem_that_cannot_hot_reload_restarts_the_app() @test
{
	Heard heard;
	defer heard.free(); // Declared first, so it runs after the close.
	defer listening = null;
	App* app = open_with_probes(&heard);
	defer app::close(app);
	Gem* gem = find_gem(app, "warm_probe");
	if (!gem)
	{
		test::@check(false, "warm_probe is not in %s: build.sh builds it before the tests", PROBES);
		return;
	}

	test::eq(gems::reload(gem), ReloadKind.WARM);
	test::eq(app.state, AppState.RELOADING);
	test::eq(heard.count("warm_probe: unloaded"), 0); // Nothing happens until the frame ends.

	bool? running = app::pump(app);
	if (catch err = running)
	{
		test::@check(false, "the frame failed: %s", err);
		return;
	}
	test::eq(running, false);

	app = app::warm_reload(app);
	test::eq(app.state, AppState.RUNNING);
	test::eq(app.warm_reloads, 1u);
	test::eq(app.gems.len(), 2);
	// Every gem went down and came back, not just the one reloaded.
	test::eq(heard.count("warm_probe: unloaded"), 1);
	test::eq(heard.count("warm_probe: loaded"), 2);
	test::eq(heard.count("hot_probe: loaded"), 2);
	test::eq(heard.count("hot_probe: reloaded"), 0);
}
