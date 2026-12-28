<* Tests of the option `--name`. *>
module magic::tests::cli;
import magic;

fn void the_name_option_names_the_window() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.window.title, "Tested");
}
