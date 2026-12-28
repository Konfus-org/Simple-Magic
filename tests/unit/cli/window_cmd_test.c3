<* Tests of the option `--window`. *>
module magic::tests::cli;
import magic;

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

    app.commands.init(&app, { "app", "--window", "800", "600", "sideways" });
    defer app.commands.free();

    test::eq(app.window.size.width, 0u);
}

fn void the_window_option_with_part_of_a_modes_name_leaves_the_size_alone() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--window", "800", "600", "full" });
    defer app.commands.free();

    test::eq(app.window.size.width, 0u);
}

fn void the_window_option_with_too_few_values_leaves_the_size_alone() @test
{
    app::Application app;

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
