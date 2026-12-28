<* Tests of the command `fps`. *>
module magic::tests::cli;
import magic;

fn void the_fps_command_logs_the_frame_rate() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.frame.next(1000);
        app.frame.next(1016);
        app.commands.queue.push("fps", {});

        app.commands.update(app);

        test::eq(heard.count("FPS: 62.5"), 1);
    };
}
