<* The file watcher: reloading probe gems whose files change. *>
module magic::tests::gems;
import magic;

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
