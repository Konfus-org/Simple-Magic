<* Loading, unloading and reloading the probe gems. *>
module magic::tests::gems;
import magic;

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

fn void a_hot_reload_unloads_the_old_library() @test
{
	@with_probes({ HOT_PROBE }; App* app, Heard* heard, String folder)
	{
		loaded(app, "hot_probe").reload();

		test::eq(heard.count("hot_probe: unloaded"), 1);
	};
}

fn void a_hot_reload_loads_the_new_library() @test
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

fn void a_hot_reload_drops_what_the_old_library_left_registered() @test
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
