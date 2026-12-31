<* Tests of the option `--window`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_window_option_sets_the_height() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--window", "800", "600", "windowed" });
    defer app.commands.free();

    test::eq(app.window.size.height, 600u);
}

fn void the_window_option_sets_the_window_mode() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--window", "800", "600", "fullscreen" });
    defer app.commands.free();

    test::eq(app.window.mode, platform::WindowMode.FULLSCREEN);
}

fn void the_window_option_reads_the_mode_in_any_letter_case() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--window", "800", "600", "FullScreen" });
    defer app.commands.free();

    test::eq(app.window.mode, platform::WindowMode.FULLSCREEN);
}

fn void the_window_option_with_an_unknown_mode_leaves_the_size_alone() @test
{
    app::Application app;
    defer app.log.free();

    app.commands.init(&app, { "app", "--window", "800", "600", "sideways" });
    defer app.commands.free();

    test::eq(app.window.size.width, 0u);
}

fn void the_window_option_with_part_of_a_modes_name_leaves_the_size_alone() @test
{
    app::Application app;
    defer app.log.free();

    app.commands.init(&app, { "app", "--window", "800", "600", "full" });
    defer app.commands.free();

    test::eq(app.window.size.width, 0u);
}

fn void the_window_option_with_too_few_values_leaves_the_size_alone() @test
{
    app::Application app;
    defer app.log.free();

    app.commands.init(&app, { "app", "--window", "800", "600" });
    defer app.commands.free();

    test::eq(app.window.size.width, 0u);
}

fn void a_window_command_that_runs_later_changes_the_open_window() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.commands.queue.push("window", { "800", "600", "windowed" });

        app.commands.process_queue(app);

        test::eq(machine.calls.count("apply_window"), 1);
    };
}

fn void the_window_option_warns_about_a_width_that_is_no_number() @test
{
    @with_commands({ "app", "--window", "abc", "600", "windowed" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--window: 'abc' x '600' is not a window size"), 1);
    };
}

fn void the_window_option_warns_about_a_height_that_is_no_number() @test
{
    @with_commands({ "app", "--window", "800", "abc", "windowed" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--window: '800' x 'abc' is not a window size"), 1);
    };
}

fn void the_window_option_with_a_bad_size_changes_nothing() @test
{
    @with_commands({ "app", "--window", "800", "abc", "fullscreen" }; app::Application* app, Heard* heard)
    {
        test::eq(app.window.size.width, 0u);
        test::eq(app.window.mode, platform::WindowMode.WINDOWED);
    };
}

fn void the_window_option_warns_about_an_unknown_mode() @test
{
    @with_commands({ "app", "--window", "800", "600", "sideways" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--window: 'sideways' is not a window mode"), 1);
    };
}

fn void the_window_option_warns_about_too_few_values() @test
{
    @with_commands({ "app", "--window", "800", "600" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--window needs 3 values"), 1);
    };
}
