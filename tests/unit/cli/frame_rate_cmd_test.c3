<* Tests of the frame rate report. *>
module magic::tests::cli;
import magic;

fn void the_fps_option_logs_the_frame_rate() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--fps", "0" });
        defer app.commands.free();

        app.frame_rate.update(&app.log, 16);

        test::eq(heard.count("FPS: 62.5"), 1);
    };
}

fn void the_frame_rate_is_averaged_over_the_frames_since_the_last_report() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--fps", "0.1" });
        defer app.commands.free();
        app.frame_rate.update(&app.log, 40);
        app.frame_rate.update(&app.log, 40);

        app.frame_rate.update(&app.log, 20);

        test::eq(heard.count("FPS: 30.0"), 1);
    };
}

fn void a_report_starts_the_next_average_afresh() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--fps", "0" });
        defer app.commands.free();
        app.frame_rate.update(&app.log, 1000);

        app.frame_rate.update(&app.log, 16);

        test::eq(heard.count("FPS: 62.5"), 1);
    };
}

fn void the_fps_option_waits_its_seconds_between_reports() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--fps", "2" });
        defer app.commands.free();

        app.frame_rate.update(&app.log, 1999);

        test::eq(heard.count("FPS:"), 0);
    };
}

fn void without_the_fps_option_no_frame_rate_is_logged() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--name", "Tested" });
        defer app.commands.free();

        app.frame_rate.update(&app.log, 16);

        test::eq(heard.count("FPS:"), 0);
    };
}

fn void a_frame_rate_under_the_floor_is_warned_about() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--fps", "0" });
        defer app.commands.free();

        app.frame_rate.update(&app.log, 1000);

        test::eq(heard.count("FPS dropped below"), 1);
    };
}

fn void a_frame_rate_over_the_floor_is_not_warned_about() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--fps", "0" });
        defer app.commands.free();

        app.frame_rate.update(&app.log, 16);

        test::eq(heard.count("FPS dropped below"), 0);
    };
}

fn void the_fps_option_with_seconds_that_are_no_number_logs_no_frame_rate() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(&app, { "app", "--fps", "soon" });
        defer app.commands.free();

        app.frame_rate.update(&app.log, 16);

        test::eq(heard.count("FPS:"), 0);
    };
}
