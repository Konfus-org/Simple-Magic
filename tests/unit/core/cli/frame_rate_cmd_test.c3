<* Tests of the command `fps`. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void the_fps_command_logs_the_frame_rate() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.frame.next(1000);
        app.frame.next(1016);
        app.commands.queue.push("fps", {});

        app.commands.process_queue(app);

        test::eq(heard.count("FPS: 62.5"), 1);
    };
}

fn void the_fps_option_says_that_the_first_frame_has_no_rate() @test
{
    @with_commands({ "app", "--fps" }; app::Application* app, Heard* heard)
    {
        app.frame.next(1000);

        app.commands.process_queue(app);

        test::eq(heard.count("There is no frame rate before the second frame."), 1);
    };
}
