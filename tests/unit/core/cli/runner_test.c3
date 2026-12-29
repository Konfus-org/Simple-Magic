<* Tests of the runner: the command line, and the runs that wait. *>
module magic::tests::cli;
import magic;

// --- Public API ---

fn void an_option_runs_by_its_long_name() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.name, "Tested");
}

fn void an_option_runs_by_its_first_letter() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "-n", "Tested" });
    defer app.commands.free();

    test::eq(app.name, "Tested");
}

fn void every_option_on_the_line_runs() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--name", "Tested", "--window", "800", "600", "fullscreen" });
    defer app.commands.free();

    test::eq(app.window.size.width, 800u);
}

fn void an_option_takes_no_arguments_past_the_next_option() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--window", "800", "600", "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.window.size.width, 0u);
}

fn void option_names_are_lower_case() @test
{
    @with_commands({ "app", "--NAME", "Tested" }; app::Application* app, Heard* heard)
    {
        test::eq(app.name, "");
    };
}

fn void part_of_a_name_is_not_an_option() @test
{
    @with_commands({ "app", "--nam", "Tested" }; app::Application* app, Heard* heard)
    {
        test::eq(app.name, "");
    };
}

fn void the_program_name_is_not_an_option() @test
{
    app::Application app;

    app.commands.init(&app, { "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.name, "");
}

fn void a_stray_argument_ends_the_command_line() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "stray", "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.name, "");
}

fn void a_lone_dash_ends_the_command_line() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "-", "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.name, "");
}

fn void two_dashes_with_no_name_end_the_command_line() @test
{
    app::Application app;

    app.commands.init(&app, { "app", "--", "--name", "Tested" });
    defer app.commands.free();

    test::eq(app.name, "");
}

fn void an_unknown_option_is_skipped() @test
{
    @with_commands({ "app", "--bogus", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        test::eq(app.name, "Tested");
    };
}

fn void an_unknown_option_is_warned_about_at_the_update() @test
{
    @with_commands({ "app", "--bogus" }; app::Application* app, Heard* heard)
    {
        app.commands.process_queue(app);

        test::eq(heard.count("unknown option: bogus"), 1);
    };
}

fn void an_unknown_option_is_warned_about_one_time() @test
{
    @with_commands({ "app", "--bogus" }; app::Application* app, Heard* heard)
    {
        app.commands.process_queue(app);

        app.commands.process_queue(app);

        test::eq(heard.count("unknown option: bogus"), 1);
    };
}

fn void a_core_option_is_not_warned_about() @test
{
    @with_commands({ "app", "--name", "Tested", "-f" }; app::Application* app, Heard* heard)
    {
        app.commands.process_queue(app);

        test::eq(heard.count("unknown option"), 0);
    };
}

fn void the_option_of_a_registered_command_is_not_warned_about() @test
{
    @with_commands({ "app", "--greet" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);
        app.commands.process_queue(app);

        test::eq(heard.count("unknown option"), 0);
    };
}

fn void a_command_does_not_run_when_it_is_registered() @test
{
    @with_commands({ "app", "--greet" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);

        test::eq(r.runs, 0);
    };
}

fn void the_option_of_a_command_runs_at_the_update() @test
{
    @with_commands({ "app", "--greet" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);

        app.commands.process_queue(app);

        test::eq(r.runs, 1);
    };
}

fn void the_option_of_a_command_runs_by_its_short_name() @test
{
    @with_commands({ "app", "-g" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register(
            (cli::Command){ .name = "greet", .short_name = "g" }.bind(&r, &record),
            &app.log
        );

        app.commands.process_queue(app);

        test::eq(r.runs, 1);
    };
}

fn void a_command_gets_the_arguments_of_its_option() @test
{
    @with_commands({ "app", "--greet", "Ada", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);

        app.commands.process_queue(app);

        test::eq(r.first, "Ada");
    };
}

fn void a_command_takes_no_arguments_past_the_next_option() @test
{
    @with_commands({ "app", "--greet", "Ada", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);

        app.commands.process_queue(app);

        test::eq(r.arg_count, 1);
    };
}

fn void a_command_runs_one_time_for_each_of_its_options() @test
{
    @with_commands({ "app", "--greet", "Ada", "--greet", "Grace" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);

        app.commands.process_queue(app);

        test::eq(r.runs, 2);
    };
}

fn void a_command_does_not_run_when_its_option_is_absent() @test
{
    @with_commands({ "app", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);

        app.commands.process_queue(app);

        test::eq(r.runs, 0);
    };
}

fn void a_queued_command_does_not_run_before_the_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);

        app.commands.queue.push("greet", { "Ada" });

        test::eq(r.runs, 0);
    };
}

fn void a_queued_command_runs_at_the_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);
        app.commands.queue.push("greet", { "Ada" });

        app.commands.process_queue(app);

        test::eq(r.first, "Ada");
    };
}

fn void a_queued_command_runs_one_time() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);
        app.commands.queue.push("greet", {});
        app.commands.process_queue(app);

        app.commands.process_queue(app);

        test::eq(r.runs, 1);
    };
}

fn void the_queue_keeps_its_own_copy_of_the_arguments() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);
        char[3] text = { 'A', 'd', 'a' };
        app.commands.queue.push("greet", { (String)&text });
        text[0] = 'I';

        app.commands.process_queue(app);

        test::eq(r.first, "Ada");
    };
}

fn void queued_commands_run_in_the_order_of_the_queue() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);
        app.commands.queue.push("greet", { "Ada" });
        app.commands.queue.push("greet", { "Grace" });

        app.commands.process_queue(app);

        test::eq(r.first, "Grace");
    };
}

fn void a_queued_name_that_no_command_has_is_warned_about() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.queue.push("nope", {});

        app.commands.process_queue(app);

        test::eq(heard.count("unknown option: nope"), 1);
    };
}

fn void a_command_that_was_unregistered_before_the_update_does_not_run() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &record), &app.log);
        app.commands.queue.push("greet", {});
        app.commands.registry.unregister("greet");

        app.commands.process_queue(app);

        test::eq(r.runs, 0);
    };
}

fn void a_command_that_a_command_queues_waits_for_the_next_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "again" }.bind(&r, &run_and_queue_again), &app.log);
        app.commands.queue.push("again", {});

        app.commands.process_queue(app);

        test::eq(r.runs, 1);
    };
}

fn void a_command_that_a_command_queues_runs_at_the_next_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "again" }.bind(&r, &run_and_queue_again), &app.log);
        app.commands.queue.push("again", {});
        app.commands.process_queue(app);

        app.commands.process_queue(app);

        test::eq(r.runs, 2);
    };
}

fn void a_command_with_the_name_of_a_core_option_is_refused() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        bool registered = app.commands.registry.register({ .name = "name", .action = &ignore }, &app.log);

        test::eq(registered, false);
    };
}

fn void a_command_with_the_short_name_of_a_core_option_is_refused() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        bool registered = app.commands.registry.register(
            { .name = "nickname", .short_name = "n", .action = &ignore },
            &app.log
        );

        test::eq(registered, false);
    };
}

fn void a_command_with_the_name_of_a_core_option_is_warned_about() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.registry.register({ .name = "name", .action = &ignore }, &app.log);

        test::eq(heard.count("Command 'name' is not registered"), 1);
    };
}

fn void a_command_that_is_refused_does_not_run() @test
{
    @with_commands({ "app", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        Recorder r;
        app.commands.registry.register((cli::Command){ .name = "name" }.bind(&r, &record), &app.log);

        app.commands.process_queue(app);

        test::eq(r.runs, 0);
    };
}

fn void a_command_is_not_listed_with_no_help_on_the_command_line() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.registry.register({ .name = "greet", .desc = "Say hello", .action = &ignore }, &app.log);

        app.commands.process_queue(app);

        test::eq(heard.count("Say hello"), 0);
    };
}

fn void an_unregistered_command_is_no_longer_found() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.registry.register({ .name = "greet", .action = &ignore }, &app.log);

        app.commands.registry.unregister("greet");

        test::@error(app.commands.registry.try_find("greet"), NOT_FOUND);
    };
}

fn void a_command_of_the_engine_runs_from_the_queue() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.queue.push("name", { "Late" });

        app.commands.process_queue(app);

        test::eq(app.name, "Late"); // The queue freed the argument, so the name is a copy.
    };
}

fn void a_kept_text_does_not_change_with_its_source() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        char[4] source = "text";

        String kept = app.commands.keep((String)&source);
        source[0] = 'n';

        test::eq(kept, "text");
    };
}

fn void find_args_gives_the_last_option_with_enough_arguments() @test
{
    const cli::Command NAME = { .name = "name", .short_name = "n" };
    String[*] argv = { "app", "--name", "a", "-f", "-n", "b", "c", "--name", "stray" };

    test::eq(cli::find_args(argv[..], NAME, 1)[0], "stray");
    test::eq(cli::find_args(argv[..], NAME, 2)[0], "b");
    test::eq(cli::find_args(argv[..], NAME, 3).len, 0);
    test::eq(cli::find_args({ "app", "stray", "--name", "a" }, NAME, 1).len, 0);
}

// --- Private API ---

<* Runs the body with an app that has a log, its commands and the command line `args`. *>
macro @with_commands(String[] args; @body(app::Application* app, Heard* heard))
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.sinks.init(mem, 0); // Not `init`, so that the test does not write to the console.
        defer app.log.free();
        app.log.add_sink(heard);
        app.commands.init(&app, args);
        defer app.commands.free();
        @body(&app, heard);
    };
}

<*
 A hook that counts its run and queues its own command again.

 @param [&inout] r
 @param [&inout] app
 @param [in] args
*>
fn void run_and_queue_again(Recorder* r, app::Application* app, String[] args)
{
    r.runs++;
    app.commands.queue.push("again", {});
}
