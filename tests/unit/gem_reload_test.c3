<*
 Loading, reloading and watching real gems: the probe gems in tests/gems,
 which build.sh builds into build/TestGems before the tests run. Each test
 loads copies of them from a folder of its own, so a test can change a gem's
 file without touching the build.
*>
module magic::tests::gem_reload;
import std::io, libc, magic, magic::tests::support;

const String PROBES = "build/TestGems";
const String HOT_PROBE = "probe-hot" +++ gems::SHARED_LIB_EXT;
const String WARM_PROBE = "probe-warm" +++ gems::SHARED_LIB_EXT;
const String DEPENDENT_PROBE = "probe-dependent" +++ gems::SHARED_LIB_EXT;

<* The running test's `Heard`, while it listens. *>
Heard* listening;

fn void hear(log::Level level, String file, int line, String message)
{
	if (listening) listening.add(message);
}

<* Starts `heard` listening to the log in on_init, so every gem's on_load is heard. *>
struct Listening (app::Hooks)
{
	Heard* heard;
}

<* @param [&inout] app *>
fn void Listening.on_init(&self, App* app) @dynamic
{
	listening = self.heard;
	app.log.register(&hear);
}

<*
 Run the body with an app open on copies of `probes`, in a folder of the
 test's own, and `heard` listening to its log. The app's file watcher is on,
 whatever the build: the tests that change files pump it by hand.
*>
macro @with_probes(String[] probes; @body(App* app, Heard* heard, String folder))
{
	Heard heard;
	heard.init();
	defer heard.free(); // Declared first, so it runs after the close.
	defer listening = null;

	support::@with_temp_folder("magic_gem_reload_test"; String folder)
	{
		Platform files = { .api = platform::DEFAULTS };
		foreach (probe : probes)
		{
			String from = string::tformat("%s/%s", PROBES, probe);
			if (!files.copy_file(from, string::tformat("%s/%s", folder, probe)))
			{
				test::@check(false, "'%s' did not copy: build.sh builds it before the tests", from);
				return;
			}
		}

		Listening hooks = { &heard };
		support::@with_app({ "app", "--dirs", ".", folder, "Assets" }, &hooks; App* app)
		{
			app.gems.watcher.enabled = true;
			@body(app, &heard, folder);
		};
	};
}

<*
 The loaded gem called `name`; fails the test if it is not loaded.

 @param [&in] app
*>
fn Gem* loaded(App* app, String name)
{
	Gem* gem = app.gems.find(name);
	if (!gem) test::@check(false, "'%s' is not loaded", name);
	return gem;
}

<*
 Give the file a different modification time, as a rebuild would: a second
 the file has never had, so even second-grained stamps see it change.
*>
fn void touch(String folder, String probe, Time_t when = 1_000_000_000)
{
	String file = string::tformat("%s/%s", folder, probe);
	if (catch err = file::set_modified_time(file, when)) test::@check(false, "'%s' was not touched: %s", file, err);
}

<*
 Pump the watcher at each of `times`, in milliseconds since the app opened.

 @param [&inout] app
 @param [in] times
*>
fn void watch_at(App* app, Millis[] times)
{
	foreach (now : times) app.gems.pump(now);
}

// Loading

fn void gems_in_the_gem_folder_are_loaded() @test
{
	@with_probes({ HOT_PROBE, WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		test::ne(app.gems.find("hot_probe"), null);
		test::ne(app.gems.find("warm_probe"), null);
	};
}

fn void loading_a_gem_runs_its_on_load() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		test::eq(heard.count("hot_probe: loaded"), 1);
	};
}

fn void a_gem_loads_alongside_the_gem_it_requires() @test
{
	@with_probes({ DEPENDENT_PROBE, HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		test::ne(app.gems.find("dependent_probe"), null);
	};
}

fn void a_gem_whose_requirement_is_missing_is_not_loaded() @test
{
	@with_probes({ DEPENDENT_PROBE }; App* app, Heard* heard, String folder)
	{
		test::eq(app.gems.find("dependent_probe"), null);
	};
}

fn void a_missing_file_does_not_load() @test
{
	@with_probes({}; App* app, Heard* heard, String folder)
	{
		Gem*? gem = app.gems.load(string::tformat("%s/missing%s", folder, gems::SHARED_LIB_EXT));

		test::eq(@ok(gem), false);
	};
}

fn void unloading_a_gem_runs_its_on_unload() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		Gem* gem = loaded(app, "hot_probe");

		app.gems.unload(gem);

		test::eq(heard.count("hot_probe: unloaded"), 1);
	};
}

fn void an_unloaded_gem_is_no_longer_found() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		Gem* gem = loaded(app, "hot_probe");

		app.gems.unload(gem);

		test::eq(app.gems.find("hot_probe"), null);
	};
}

// Hot reloads

fn void a_gem_hot_reloads_unless_it_says_otherwise() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		ReloadKind kind = loaded(app, "hot_probe").reload();

		test::eq(kind, ReloadKind.HOT);
	};
}

fn void a_hot_reload_keeps_the_app_running() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "hot_probe").reload();

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void a_hot_reload_unloads_the_old_image() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "hot_probe").reload();

		test::eq(heard.count("hot_probe: unloaded"), 1);
	};
}

fn void a_hot_reload_loads_the_new_image() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "hot_probe").reload();

		test::eq(heard.count("hot_probe: loaded"), 2);
	};
}

fn void a_hot_reload_carries_state_across() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "hot_probe").reload();

		test::eq(heard.count("hot_probe: reloaded with 'carried'"), 1);
	};
}

fn void a_hot_reload_drops_what_the_old_image_left_registered() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "hot_probe").reload();

		app.events.fire(null, { .code = WINDOW_RESIZED });
		test::eq(heard.count("hot_probe: heard WINDOW_RESIZED"), 1);
	};
}

fn void a_hot_reload_names_a_gem_that_left_callbacks_registered() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "hot_probe").reload();

		test::eq(heard.count("Gem 'hot_probe' left 1 callback(s) registered"), 1);
	};
}

// Warm reloads

fn void a_gem_that_cannot_hot_reload_asks_for_a_warm_reload() @test
{
	@with_probes({ WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		ReloadKind kind = loaded(app, "warm_probe").reload();

		test::eq(kind, ReloadKind.WARM);
	};
}

fn void a_gem_another_requires_asks_for_a_warm_reload() @test
{
	@with_probes({ HOT_PROBE, DEPENDENT_PROBE }; App* app, Heard* heard, String folder)
	{
		ReloadKind kind = loaded(app, "hot_probe").reload();

		test::eq(kind, ReloadKind.WARM);
	};
}

fn void asking_for_a_warm_reload_leaves_the_gems_until_the_frame_ends() @test
{
	@with_probes({ WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "warm_probe").reload();

		test::eq(heard.count("warm_probe: unloaded"), 0);
	};
}

fn void a_warm_reload_unloads_every_gem() @test
{
	@with_probes({ HOT_PROBE, WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "warm_probe").reload();

		app.warm_reload();

		test::eq(heard.count("warm_probe: unloaded"), 1);
		test::eq(heard.count("hot_probe: unloaded"), 1);
	};
}

fn void a_warm_reload_loads_every_gem_fresh() @test
{
	@with_probes({ HOT_PROBE, WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "warm_probe").reload();

		app.warm_reload();

		test::eq(heard.count("hot_probe: loaded"), 2);
		test::eq(heard.count("hot_probe: reloaded"), 0);
	};
}

// The file watcher

fn void the_watcher_leaves_an_unchanged_gem_alone() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		watch_at(app, { 0, 250, 500, 750, 1000 });

		test::eq(heard.count("hot_probe: unloaded"), 0);
	};
}

fn void the_watcher_reloads_a_changed_gem_once_it_settles() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		watch_at(app, { 0 });
		touch(folder, HOT_PROBE);

		watch_at(app, { 250, 500 });

		test::eq(heard.count("hot_probe: reloaded with 'carried'"), 1);
	};
}

fn void the_watcher_waits_for_a_change_to_settle() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		app.gems.watcher.settle_time = 1000; // Longer than a poll, so polling alone would not wait.
		watch_at(app, { 0 });
		touch(folder, HOT_PROBE);

		watch_at(app, { 250, 500, 750, 1000 });

		test::eq(heard.count("hot_probe: unloaded"), 0);
	};
}

fn void the_watcher_waits_while_a_file_keeps_changing() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		watch_at(app, { 0 });
		touch(folder, HOT_PROBE, 1_000_000_000);
		watch_at(app, { 250 });
		touch(folder, HOT_PROBE, 1_000_000_100);

		watch_at(app, { 500 });

		test::eq(heard.count("hot_probe: unloaded"), 0);
	};
}

fn void the_watcher_waits_out_a_file_gone_mid_build() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		watch_at(app, { 0 });
		app.platform.delete_file(string::tformat("%s/%s", folder, HOT_PROBE));

		watch_at(app, { 250, 500, 750 });

		test::eq(heard.count("hot_probe: unloaded"), 0);
	};
}

fn void the_watcher_reloads_a_changed_gem_only_once() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		watch_at(app, { 0 });
		touch(folder, HOT_PROBE);

		watch_at(app, { 250, 500, 750, 1000, 1250 });

		test::eq(heard.count("hot_probe: unloaded"), 1);
	};
}

fn void the_watcher_asks_for_a_warm_reload_for_a_gem_that_needs_one() @test
{
	@with_probes({ WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		watch_at(app, { 0 });
		touch(folder, WARM_PROBE);

		watch_at(app, { 250, 500 });

		test::eq(app.state, app::State.RELOADING);
	};
}

fn void a_disabled_watcher_reloads_nothing() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		app.gems.watcher.enabled = false;
		watch_at(app, { 0 });
		touch(folder, HOT_PROBE);

		watch_at(app, { 250, 500, 750 });

		test::eq(heard.count("hot_probe: unloaded"), 0);
	};
}

<* Stamps from another platform's clock: never equal to the standard library's. *>
fn long another_clock(String path) => 1;

fn void a_new_platform_clock_is_not_a_change() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		watch_at(app, { 0 });
		app.platform.api.modified_time = &another_clock; // As a platform gem coming up would.

		watch_at(app, { 250, 500, 750 });

		test::eq(heard.count("hot_probe: unloaded"), 0);
	};
}
