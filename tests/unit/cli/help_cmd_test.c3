<* Tests of the option `--help`. *>
module magic::tests::cli;
import magic;

fn void the_help_option_lists_a_registered_command() @test
{
    cli::@with_commands({ "app", "--help" }; app::Application* app, Heard* heard)
    {
        app.commands.registry.register(
            { .name = "greet", .short_name = "g", .help = "Say hello: --greet [name]", .run = &cli::record },
            &app.log
        );

        app.commands.update(app);

        test::eq(heard.count("g, greet, Say hello: --greet [name]"), 1);
    };
}

fn void the_help_option_lists_every_option_of_the_engine() @test
{
    cli::@with_commands({ "app", "--help" }; app::Application* app, Heard* heard)
    {
        app.commands.update(app);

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
