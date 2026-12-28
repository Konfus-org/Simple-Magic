<* Tests of the commands of the command line. *>
module magic::tests::cli;
import magic;

fn void an_option_runs_by_its_long_name() @test
{
    Application app;

    app.commands.run(&app, { "app", "--name", "Tested" });

    test::eq(app.name, "Tested");
}

fn void an_option_runs_by_its_first_letter() @test
{
    Application app;

    app.commands.run(&app, { "app", "-n", "Tested" });

    test::eq(app.name, "Tested");
}

fn void every_option_on_the_line_runs() @test
{
    Application app;

    app.commands.run(&app, { "app", "--name", "Tested", "--window", "800", "600", "fullscreen" });

    test::eq(app.platform.state.window.size.width, 800u);
}

fn void an_option_takes_no_arguments_past_the_next_option() @test
{
    Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "--name", "Tested" });

    test::eq(app.platform.state.window.size.width, 0u);
}

fn void option_names_are_lower_case() @test
{
    Application app;

    app.commands.run(&app, { "app", "--NAME", "Tested" });

    test::eq(app.name, "");
}

fn void part_of_a_name_is_not_an_option() @test
{
    Application app;

    app.commands.run(&app, { "app", "--nam", "Tested" });

    test::eq(app.name, "");
}

fn void the_program_name_is_not_an_option() @test
{
    Application app;

    app.commands.run(&app, { "--name", "Tested" });

    test::eq(app.name, "");
}

fn void a_stray_argument_ends_the_command_line() @test
{
    Application app;

    app.commands.run(&app, { "app", "stray", "--name", "Tested" });

    test::eq(app.name, "");
}

fn void a_lone_dash_ends_the_command_line() @test
{
    Application app;

    app.commands.run(&app, { "app", "-", "--name", "Tested" });

    test::eq(app.name, "");
}

fn void an_unknown_option_is_skipped() @test
{
    Application app;

    app.commands.run(&app, { "app", "--bogus", "--name", "Tested" });

    test::eq(app.name, "Tested");
}

fn void an_unknown_option_is_warned_about() @test
{
    support::@with_heard_log(; Log* log, Heard* heard)
    {
        Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);

        app.commands.run(&app, { "app", "--bogus" });

        test::eq(heard.count("unknown option: bogus"), 1);
    };
}

fn void the_name_option_names_the_window() @test
{
    Application app;

    app.commands.run(&app, { "app", "--name", "Tested" });

    test::eq(app.platform.state.name, "Tested");
}

fn void the_window_option_sets_the_height() @test
{
    Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "windowed" });

    test::eq(app.platform.state.window.size.height, 600u);
}

fn void the_window_option_sets_the_window_mode() @test
{
    Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "fullscreen" });

    test::eq(app.platform.state.window.mode, WindowMode.FULLSCREEN);
}

fn void the_window_option_reads_the_mode_in_any_letter_case() @test
{
    Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "FullScreen" });

    test::eq(app.platform.state.window.mode, WindowMode.FULLSCREEN);
}

fn void the_window_option_with_an_unknown_mode_leaves_the_size_alone() @test
{
    Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "sideways" });

    test::eq(app.platform.state.window.size.width, 0u);
}

fn void the_window_option_with_part_of_a_modes_name_leaves_the_size_alone() @test
{
    Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "full" });

    test::eq(app.platform.state.window.size.width, 0u);
}

fn void the_window_option_with_too_few_values_leaves_the_size_alone() @test
{
    Application app;

    app.commands.run(&app, { "app", "--window", "800", "600" });

    test::eq(app.platform.state.window.size.width, 0u);
}

fn void the_dirs_option_sets_the_root() @test
{
    Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems", "assets" });

    test::eq(app.dirs.root, "root");
}

fn void the_dirs_option_sets_the_gem_folder() @test
{
    Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems", "assets" });

    test::eq(app.dirs.gem_folder, "gems");
}

fn void the_dirs_option_sets_the_asset_folder() @test
{
    Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems", "assets" });

    test::eq(app.dirs.asset_folder, "assets");
}

fn void the_dirs_option_with_too_few_values_leaves_the_folders_alone() @test
{
    Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems" });

    test::eq(app.dirs.root, "");
}

fn void the_help_option_lists_every_option() @test
{
    support::@with_heard_log(; Log* log, Heard* heard)
    {
        Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);

        app.commands.run(&app, { "app", "--help" });

        test::eq(heard.count("--name") + heard.count("--window") + heard.count("--dirs") + heard.count("--fps")
            + heard.count("--frame-cap") + heard.count("--render-backend")
            + heard.count("headless,") + heard.count("--frames"), 8);
    };
}

fn void the_frame_cap_option_sets_the_frames_per_second() @test
{
    Application app;

    app.commands.run(&app, { "app", "--frame-cap", "60" });

    test::eq(app.frame_cap, 60u);
}

fn void the_frame_cap_option_with_no_number_leaves_the_loop_uncapped() @test
{
    Application app;

    app.commands.run(&app, { "app", "--frame-cap", "fast" });

    test::eq(app.frame_cap, 0u);
}

fn void the_render_backend_option_sets_the_backend() @test
{
    Application app;

    app.commands.run(&app, { "app", "--render-backend", "vulkan" });

    test::eq(app.render_backend, graphics::Backend.VULKAN);
}

fn void the_render_backend_option_reads_the_name_in_any_letter_case() @test
{
    Application app;

    app.commands.run(&app, { "app", "--render-backend", "Metal" });

    test::eq(app.render_backend, graphics::Backend.METAL);
}

fn void the_render_backend_option_with_an_unknown_name_leaves_the_backend_alone() @test
{
    Application app;

    app.commands.run(&app, { "app", "--render-backend", "crayons" });

    test::eq(app.render_backend, graphics::Backend.NONE);
}

fn void the_headless_option_makes_the_app_headless() @test
{
    Application app;

    app.commands.run(&app, { "app", "--headless" });

    test::eq(app.headless, true);
}

fn void the_frames_option_sets_the_frame_limit() @test
{
    Application app;

    app.commands.run(&app, { "app", "--frames", "600" });

    test::eq(app.frame_limit, 600UL);
}

fn void the_frames_option_with_no_number_sets_no_limit() @test
{
    Application app;

    app.commands.run(&app, { "app", "--frames" });

    test::eq(app.frame_limit, 0UL);
}
