<*
 The CLI gem's options, each run as the app would run it: its handler handed
 the app and a command. The gem's source is compiled into the test program,
 so no library is loaded.
*>
module magic::tests::cli;
import std::collections::list, magic, cli;

<* Run `code` with `args` against `app`, as the command registry would. *>
fn bool run(App* app, commands::Code code, String[] args)
{
	Cmd cmd = { code, args };
	return cli::on_cmd(app, &cmd);
}

fn void the_name_option_names_the_app() @test
{
	App app;

	run(&app, NAME, { "Tested" });

	test::eq(app.name, "Tested");
}

fn void the_name_option_names_the_window() @test
{
	App app;

	run(&app, NAME, { "Tested" });

	test::eq(app.platform.state.name, "Tested");
}

fn void the_name_option_without_a_name_is_refused() @test
{
	App app;

	bool taken = run(&app, NAME, {});

	test::@check(!taken);
}

fn void the_window_option_sets_the_width() @test
{
	App app;

	run(&app, WINDOW, { "800", "600", "windowed" });

	test::eq(app.platform.state.window.size.width, 800u);
}

fn void the_window_option_sets_the_height() @test
{
	App app;

	run(&app, WINDOW, { "800", "600", "windowed" });

	test::eq(app.platform.state.window.size.height, 600u);
}

fn void the_window_option_sets_the_window_mode() @test
{
	App app;

	run(&app, WINDOW, { "800", "600", "fullscreen" });

	test::eq(app.platform.state.window.mode, WindowMode.FULLSCREEN);
}

fn void the_window_option_with_an_unknown_mode_is_refused() @test
{
	App app;

	bool taken = run(&app, WINDOW, { "800", "600", "sideways" });

	test::@check(!taken);
}

fn void the_window_option_with_an_unknown_mode_leaves_the_size_alone() @test
{
	App app;

	run(&app, WINDOW, { "800", "600", "sideways" });

	test::eq(app.platform.state.window.size.width, 0u);
}

fn void the_window_option_with_too_few_values_is_refused() @test
{
	App app;

	bool taken = run(&app, WINDOW, { "800", "600" });

	test::@check(!taken);
}

fn void the_help_option_lists_every_option() @test
{
	support::@with_heard_log(; Heard* heard)
	{
		App app;

		run(&app, HELP, {});

		test::eq(heard.count("--name") + heard.count("--window") + heard.count("--fps"), 3);
	};
}

fn void a_command_that_is_not_an_option_is_not_taken() @test
{
	App app;

	bool taken = run(&app, NONE, {});

	test::@check(!taken);
}

fn void the_fps_option_logs_the_frame_rate() @test
{
	support::@with_heard_log(; Heard* heard)
	{
		App app;
		run(&app, FPS, { "0" });

		cli::on_update(&app, 16);

		test::eq(heard.count("FPS: 62.5"), 1);
	};
}

fn void the_fps_option_waits_its_seconds_between_reports() @test
{
	support::@with_heard_log(; Heard* heard)
	{
		App app;
		run(&app, FPS, { "3600" });

		cli::on_update(&app, 16);

		test::eq(heard.count("FPS:"), 0);
	};
}

fn void a_frame_rate_under_the_floor_is_warned_about() @test
{
	support::@with_heard_log(; Heard* heard)
	{
		App app;
		run(&app, FPS, { "0" });

		cli::on_update(&app, 1000);

		test::eq(heard.count("FPS dropped below"), 1);
	};
}

fn void the_fps_option_with_seconds_that_are_no_number_is_refused() @test
{
	App app;

	bool taken = run(&app, FPS, { "soon" });

	test::@check(!taken);
}

fn void a_hot_reload_is_handed_the_fps_interval() @test
{
	App app;
	run(&app, FPS, { "2" });
	List{char} state;
	state.init(mem);
	defer state.free();

	cli::on_reload(&app, &state);

	test::eq(*(Millis*)state.array_view().ptr, 2000.0);
}

fn void a_hot_reloaded_gem_takes_up_the_fps_interval_it_is_handed() @test
{
	support::@with_heard_log(; Heard* heard)
	{
		App app;
		run(&app, FPS, { "3600" });
		Millis every_frame = 0;
		List{char} state;
		state.init(mem);
		defer state.free();
		state.push_all(((char*)&every_frame)[:Millis::size]);

		cli::on_reloaded(&app, &state);
		cli::on_update(&app, 16);

		test::eq(heard.count("FPS: 62.5"), 1);
	};
}

fn void loading_the_gem_binds_its_options() @test
{
	App app;
	app.cmds.init();
	defer app.cmds.free();

	cli::on_load(&app);
	app.cmds.run({ NAME, { "Bound" } });

	test::eq(app.name, "Bound");
}

fn void unloading_the_gem_unbinds_its_options() @test
{
	App app;
	app.cmds.init();
	defer app.cmds.free();
	cli::on_load(&app);

	cli::on_unload(&app);

	test::eq(app.cmds.bindings.len(), 0);
}
