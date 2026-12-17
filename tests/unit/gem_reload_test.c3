<*
 Reloading real gems, by hand and by the file watcher: the probe gems in
 tests/gems, which build.sh builds into build/TestGems before the tests run.
 Each test loads copies of them from its own folder, so the watcher tests can
 change a gem's file without touching the build.
*>
module magic::tests::gem_reload;
import std::io, std::io::path, magic, magic::tests::support;

const String PROBES = "build/TestGems";
const String HOT_PROBE = "probe-hot" +++ gems::SHARED_LIB_EXT;
const String WARM_PROBE = "probe-warm" +++ gems::SHARED_LIB_EXT;

<* The running test's `Heard`, while it listens. *>
Heard* listening;

fn void hear(LogLevel level, String file, int line, String message)
{
	if (listening) listening.add(message);
}

<*
 Registered in on_init, so every gem's on_load is heard.

 @param [&inout] app
*>
fn void listen_to_log(App* app) => app.log.register(&hear);

<*
 Run the body with an app open on copies of `probes`, in a folder of the
 test's own, and `heard` listening to its log. Everything is closed, freed
 and deleted after.
*>
macro @with_probes(String[] probes; @body(App* app, Heard* heard, String folder))
{
	Heard heard;
	heard.init();
	defer heard.free(); // Declared first, so it runs after the close.
	listening = &heard;
	defer listening = null;

	@pool()
	{
		Path? temp = path::temp_directory(tmem);
		if (catch err = temp)
		{
			test::@check(false, "no temp directory: %s", err);
			return;
		}
		String folder = string::tformat("%s/magic_gem_reload_test", temp);
		remove_tree(folder); // Left over from an earlier run, or nothing.
		if (catch err = path::mkdir(folder, recursive: true))
		{
			test::@check(false, "'%s' was not created: %s", folder, err);
			return;
		}
		defer remove_tree(folder);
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

		App app;
		app.open({ "app", "--dirs", ".", folder, "Assets" }, { .on_init = &listen_to_log });
		defer app.close();
		@body(&app, &heard, folder);
	};
}

<* Removes `dir` and everything in it; nothing there is not a failure. *>
fn void remove_tree(String dir)
{
	if (try tree = path::tnew(dir)) (void)path::rmtree(tree);
}

<*
 Give the file a different modification time, as a rebuild would: a second
 the file has never had, so even second-grained stamps see it change.
*>
fn void touch(String file)
{
	if (catch err = file::set_modified_time(file, 1_000_000_000))
	{
		test::@check(false, "'%s' was not touched: %s", file, err);
	}
}

<*
 Pump the watcher over `millis`, a frame at a time.

 @param [&inout] app
*>
fn void watch_for(App* app, Millis from, Millis millis)
{
	for (Millis now = from; now <= from + millis; now += 16) app.gems.pump(now);
}

fn void a_gem_hot_reloads_in_place() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		Gem* gem = app.gems.find("hot_probe");
		if (!gem)
		{
			test::@check(false, "hot_probe did not load from %s", folder);
			return;
		}

		test::eq(gem.reload(), ReloadKind.HOT);
		test::eq(app.state, AppState.RUNNING);
		test::eq(gem.desc.name, "hot_probe");
		// A hot reload is a full unload and load, with the state carried across.
		test::eq(heard.count("hot_probe: unloaded"), 1);
		test::eq(heard.count("hot_probe: loaded"), 2);
		test::eq(heard.count("hot_probe: reloaded with 'carried'"), 1);
		// The old image's forgotten listener was swept before it was unmapped,
		// and the loader named the gem; only the new image's listener is left.
		test::eq(heard.count("Gem 'hot_probe' left 1 callback(s) registered"), 1);
		test::eq(app.events.by_code[EventCode.WINDOW_RESIZED.ordinal].len(), 1);
	};
}

fn void a_gem_that_cannot_hot_reload_restarts_the_app() @test
{
	@with_probes({ HOT_PROBE, WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		Gem* gem = app.gems.find("warm_probe");
		if (!gem)
		{
			test::@check(false, "warm_probe did not load from %s", folder);
			return;
		}

		test::eq(gem.reload(), ReloadKind.WARM);
		test::eq(app.state, AppState.RELOADING);
		test::eq(heard.count("warm_probe: unloaded"), 0); // Nothing happens until the frame ends.

		bool? running = app.pump();
		if (catch err = running)
		{
			test::@check(false, "the frame failed: %s", err);
			return;
		}
		test::eq(running, false);

		app.warm_reload();
		test::eq(app.state, AppState.RUNNING);
		test::eq(app.warm_reloads, 1u);
		test::eq(app.gems.loaded.len(), 2);
		// Every gem went down and came back, not just the one reloaded.
		test::eq(heard.count("warm_probe: unloaded"), 1);
		test::eq(heard.count("warm_probe: loaded"), 2);
		test::eq(heard.count("hot_probe: loaded"), 2);
		test::eq(heard.count("hot_probe: reloaded"), 0);
	};
}

fn void the_watcher_hot_reloads_a_changed_gem_once_it_settles() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		app.gems.watcher.enabled = true; // On in debug builds only.
		watch_for(app, 0, 1000);
		test::eq(heard.count("hot_probe: unloaded"), 0); // Nothing changed: nothing reloads.

		touch(string::tformat("%s/%s", folder, HOT_PROBE));
		// Noticed at the next poll, then left to settle.
		app.gems.pump(1000 + gems::WATCH_POLL_INTERVAL);
		test::eq(heard.count("hot_probe: unloaded"), 0);

		watch_for(app, 1001 + gems::WATCH_POLL_INTERVAL, gems::WATCH_SETTLE_TIME + gems::WATCH_POLL_INTERVAL);
		test::eq(heard.count(" changed."), 1);
		test::eq(heard.count("hot_probe: unloaded"), 1);
		test::eq(heard.count("hot_probe: reloaded with 'carried'"), 1);

		// The new stamp is now the one loaded: no reload after reload.
		watch_for(app, 2000, 1000);
		test::eq(heard.count("hot_probe: unloaded"), 1);
	};
}

fn void the_watcher_restarts_the_app_for_a_gem_that_cannot_hot_reload() @test
{
	@with_probes({ WARM_PROBE }; App* app, Heard* heard, String folder)
	{
		app.gems.watcher.enabled = true;
		watch_for(app, 0, 1000);
		touch(string::tformat("%s/%s", folder, WARM_PROBE));
		watch_for(app, 1001, 1000);
		test::eq(app.state, AppState.RELOADING);
		test::eq(heard.count(" changed."), 1);
		test::eq(heard.count("warm_probe: unloaded"), 0); // The loop does the rest, at the end of the frame.
	};
}

fn void a_disabled_watcher_reloads_nothing() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		app.gems.watcher.enabled = false;
		watch_for(app, 0, 1000);
		touch(string::tformat("%s/%s", folder, HOT_PROBE));
		watch_for(app, 1001, 1000);
		test::eq(heard.count("hot_probe: unloaded"), 0);
	};
}

<* A stamp only compares with one from the same clock. *>
fn long a_finer_clock(String path) => 1;

fn void a_new_clock_sets_a_new_baseline() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		app.gems.watcher.enabled = true;
		watch_for(app, 0, 1000);
		// A platform gem coming up with its own clock: different stamps for
		// the same file, which is not a change.
		app.platform.api.modified_time = &a_finer_clock;
		watch_for(app, 1001, 1000);
		test::eq(heard.count(" changed."), 0);
		Gem* gem = app.gems.find("hot_probe");
		if (!gem)
		{
			test::@check(false, "hot_probe did not load from %s", folder);
			return;
		}
		test::eq(gem.watch.seen, 1L);
	};
}

fn void a_change_waits_for_the_file_to_hold_still() @test
{
	FileWatch watch = { .seen = 10 };
	test::eq(watch.settled_change(10, 0, 250), false);   // Unchanged.
	test::eq(watch.settled_change(20, 100, 250), false);  // Changed: wait.
	test::eq(watch.settled_change(30, 300, 250), false);  // Still being written: wait again.
	test::eq(watch.settled_change(30, 500, 250), false);  // Not yet settled.
	test::eq(watch.settled_change(30, 550, 250), true);   // Held still long enough.
	test::eq(watch.seen, 30L);
	test::eq(watch.settled_change(30, 900, 250), false);  // Already acted on.
	test::eq(watch.settled_change(0, 1000, 250), false);  // Gone mid-build: not a change.
}
