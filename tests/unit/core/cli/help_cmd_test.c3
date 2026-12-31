<* Tests of the option `--help`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_help_option_lists_a_registered_command() @test
{
    cli::@with_commands({ "app", "--help" }; app::Application* app, Heard* heard)
    {
        app.commands.registry.register(
            { .name = "greet", .short_name = "g", .description = "Say hello: --greet [name]", .action = &cli::ignore },
            &app.log
        );
        app.state = RUNNING;

        app.commands.process_queue(app);

        test::eq(heard.count("g, greet, Say hello: --greet [name]"), 1);
    };
}

fn void the_help_option_lists_every_option_of_the_engine() @test
{
    cli::@with_commands({ "app", "--help" }; app::Application* app, Heard* heard)
    {
        app.state = RUNNING;

        app.commands.process_queue(app);

        test::eq(
            heard.count(
                "--name"
            ) + heard.count(
                "--window"
            ) + heard.count(
                "--dirs"
            ) + heard.count(
                "fps,"
            ) + heard.count(
                "--frame-cap"
            ) + heard.count("--render-backend") + heard.count("headless,") + heard.count("--frames"),
            8
        );
    };
}

fn void the_help_option_lists_the_commands_of_an_app_that_exits_in_its_first_frame() @test
{
    cli::@with_commands({ "app", "--help" }; app::Application* app, Heard* heard)
    {
        app.state = EXITING;

        app.commands.process_queue(app);

        test::eq(heard.count("headless,"), 1);
    };
}
