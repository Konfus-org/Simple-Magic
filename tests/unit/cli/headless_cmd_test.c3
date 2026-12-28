<* Tests of the option `--headless`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_headless_option_makes_the_app_headless() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--headless" });
    defer app.commands.free();

    test::eq(app.headless, true);
}

fn void a_headless_command_that_runs_later_closes_the_window() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.commands.queue.push("headless", {});

        app.commands.process_queue(app);

        test::eq(machine.calls.at(2), "shutdown");
        test::eq(machine.calls.at(3), "close_window");
    };
}
