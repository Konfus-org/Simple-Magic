<* Tests of the option `--frames`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_frames_option_sets_the_frame_limit() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--frames", "600" });
    defer app.commands.free();

    test::eq(app.frame_limit, 600UL);
}

fn void the_frames_option_with_no_number_sets_no_limit() @test
{
    app::Application app;
    defer app.log.free();

    app.commands.init(&app, { "app", "--frames" });
    defer app.commands.free();

    test::eq(app.frame_limit, 0UL);
}

fn void the_frames_option_warns_about_no_value() @test
{
    @with_commands({ "app", "--frames" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--frames needs a number of frames"), 1);
    };
}
