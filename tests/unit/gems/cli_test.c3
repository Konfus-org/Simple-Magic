<* The CLI gem: the command line's options, bound once the gem is loaded. *>
module magic::tests::gems;
import magic;

const String BUILT_GEMS = "build/Gems";
const String CLI_GEM = "CLI" +++ gems::SHARED_LIB_EXT;

fn void the_name_option_names_the_app() @test
{
	@with_probes({ CLI_GEM }, { "app", "--name", "Tested" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		test::eq(app.name, "Tested");
	};
}

fn void the_name_option_names_the_window() @test
{
	@with_probes({ CLI_GEM }, { "app", "--name", "Tested" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		test::eq(app.platform.state.name, "Tested");
	};
}

fn void the_window_option_sizes_the_window() @test
{
	@with_probes({ CLI_GEM }, { "app", "--window", "800", "600", "windowed" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		test::eq(app.platform.state.window.size.width, 800u);
		test::eq(app.platform.state.window.size.height, 600u);
	};
}

fn void the_window_option_sets_the_window_mode() @test
{
	@with_probes({ CLI_GEM }, { "app", "--window", "800", "600", "fullscreen" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		test::eq(app.platform.state.window.mode, WindowMode.FULLSCREEN);
	};
}

fn void the_window_option_reads_the_mode_in_any_case() @test
{
	@with_probes({ CLI_GEM }, { "app", "--window", "800", "600", "FullScreen" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		test::eq(app.platform.state.window.mode, WindowMode.FULLSCREEN);
	};
}

fn void an_unknown_window_mode_leaves_the_window_as_it_was() @test
{
	@with_probes({ CLI_GEM }, { "app", "--window", "800", "600", "sideways" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		test::eq(app.platform.state.window.size.width, 0u);
	};
}

fn void the_help_option_lists_the_options() @test
{
	@with_probes({ CLI_GEM }, { "app", "--help" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		test::eq(heard.count("--window <width> <height>"), 1);
	};
}

fn void without_the_gem_the_options_do_nothing() @test
{
	@with_probes({}, { "app", "--name", "Tested" }; App* app, Heard* heard, String folder)
	{
		test::eq(app.name, "Magic");
	};
}

fn void a_warm_reload_reads_the_command_line_again() @test
{
	@with_probes({ CLI_GEM }, { "app", "--name", "Warm" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		app.warm_reload();

		test::eq(app.name, "Warm");
	};
}

fn void unloading_the_gem_unbinds_its_options() @test
{
	@with_probes({ CLI_GEM }, { "app" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		app.gems.unload(loaded(app, "CLI"));

		test::eq(app.cmds.bindings.len(), 0);
	};
}

fn void the_fps_option_logs_the_frame_rate() @test
{
	@with_probes({ CLI_GEM }, { "app", "--fps", "0" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		loaded(app, "CLI").desc.hooks.on_update(app, 16);

		test::eq(heard.count("FPS: 62.5"), 1);
	};
}

fn void without_the_fps_option_the_frame_rate_is_not_logged() @test
{
	@with_probes({ CLI_GEM }, { "app" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		loaded(app, "CLI").desc.hooks.on_update(app, 16);

		test::eq(heard.count("FPS:"), 0);
	};
}

fn void a_hot_reload_keeps_the_fps_option() @test
{
	@with_probes({ CLI_GEM }, { "app", "--fps", "0" }, BUILT_GEMS; App* app, Heard* heard, String folder)
	{
		loaded(app, "CLI").reload();
		loaded(app, "CLI").desc.hooks.on_update(app, 16);

		test::eq(heard.count("FPS: 62.5"), 1);
	};
}
