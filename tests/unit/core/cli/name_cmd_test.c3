<* Tests of the option `--name`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_name_option_names_the_app() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.name, "Tested");
}

fn void a_name_that_runs_later_renames_the_open_window() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.commands.queue.push("name", { "Late" });

        app.commands.process_queue(app);

        support::check_title(app, "Late", 0);
        test::eq(machine.calls.count("apply_window"), 1);
    };
}

fn void the_name_option_warns_about_no_value() @test
{
    @with_commands({ "app", "--name" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--name needs a value"), 1);
    };
}
