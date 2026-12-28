<* Tests of the option `--headless`. *>
module magic::tests::cli;
import magic;

fn void the_headless_option_makes_the_app_headless() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--headless" });
    defer app.commands.free();

    test::eq(app.headless, true);
}
