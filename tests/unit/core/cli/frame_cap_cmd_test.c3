<* Tests of the option `--frame-cap`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_frame_cap_option_sets_the_frames_per_second() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--frame-cap", "60" });
    defer app.commands.free();

    test::eq(app.frame_cap, 60u);
}

fn void the_frame_cap_option_with_no_number_leaves_the_loop_uncapped() @test
{
    app::Application app;
    defer app.log.free();

    app.commands.init(&app, { "app", "--frame-cap", "fast" });
    defer app.commands.free();

    test::eq(app.frame_cap, 0u);
}

fn void the_frame_cap_option_warns_about_a_value_that_is_no_number() @test
{
    @with_commands({ "app", "--frame-cap", "fast" }; app::Application* app, Heard* heard)
    {
        test::eq(heard.count("--frame-cap needs a number of frames per second"), 1);
    };
}
