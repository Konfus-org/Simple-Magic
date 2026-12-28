<* Tests of the commands of the command line. *>
module magic::tests::cli;
import magic;

<* Runs the body with an app that has a log, its commands and the command line `args`. *>
macro @with_commands(String[] args; @body(app::Application* app, Heard* heard))
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.log.init(mem);
        defer app.log.free();
        app.log.register(&support::hear, heard);
        app.commands.init(mem, &app.log);
        defer app.commands.free();
        app.args = args;
        @body(&app, heard);
    };
}

fn void an_option_runs_by_its_long_name() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--name", "Tested" });

    test::eq(app.name, "Tested");
}

fn void an_option_runs_by_its_first_letter() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "-n", "Tested" });

    test::eq(app.name, "Tested");
}

fn void every_option_on_the_line_runs() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--name", "Tested", "--window", "800", "600", "fullscreen" });

    test::eq(app.window.size.width, 800u);
}

fn void an_option_takes_no_arguments_past_the_next_option() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "--name", "Tested" });

    test::eq(app.window.size.width, 0u);
}

fn void option_names_are_lower_case() @test
{
    @with_commands({ "app", "--NAME", "Tested" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);

        test::eq(app.name, "");
    };
}

fn void part_of_a_name_is_not_an_option() @test
{
    @with_commands({ "app", "--nam", "Tested" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);

        test::eq(app.name, "");
    };
}

fn void the_program_name_is_not_an_option() @test
{
    app::Application app;

    app.commands.run(&app, { "--name", "Tested" });

    test::eq(app.name, "");
}

fn void a_stray_argument_ends_the_command_line() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "stray", "--name", "Tested" });

    test::eq(app.name, "");
}

fn void a_lone_dash_ends_the_command_line() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "-", "--name", "Tested" });

    test::eq(app.name, "");
}

fn void an_unknown_option_is_skipped() @test
{
    @with_commands({ "app", "--bogus", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);

        test::eq(app.name, "Tested");
    };
}

fn void an_unknown_option_is_warned_about_at_the_update() @test
{
    @with_commands({ "app", "--bogus" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);

        app.commands.update(app);

        test::eq(heard.count("unknown option: bogus"), 1);
    };
}

fn void an_unknown_option_is_warned_about_one_time() @test
{
    @with_commands({ "app", "--bogus" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);
        app.commands.update(app);

        app.commands.update(app);

        test::eq(heard.count("unknown option: bogus"), 1);
    };
}

fn void a_core_option_is_not_warned_about() @test
{
    @with_commands({ "app", "--name", "Tested", "-f" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);

        app.commands.update(app);

        test::eq(heard.count("unknown option"), 0);
    };
}

fn void the_option_of_a_registered_command_is_not_warned_about() @test
{
    @with_commands({ "app", "--greet" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });
        app.commands.run(app, app.args);

        app.commands.update(app);

        test::eq(heard.count("unknown option"), 0);
    };
}

fn void a_command_does_not_run_when_it_is_registered() @test
{
    @with_commands({ "app", "--greet" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);

        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        test::eq(r.runs, 0);
    };
}

fn void the_option_of_a_command_runs_at_the_update() @test
{
    @with_commands({ "app", "--greet" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        app.commands.update(app);

        test::eq(r.runs, 1);
    };
}

fn void the_option_of_a_command_runs_by_its_short_name() @test
{
    @with_commands({ "app", "-g" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);
        app.commands.register({ .name = "greet", .short_name = "g", .run = &commands::record, .context = &r });

        app.commands.update(app);

        test::eq(r.runs, 1);
    };
}

fn void a_command_gets_the_arguments_of_its_option() @test
{
    @with_commands({ "app", "--greet", "Ada", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        app.commands.update(app);

        test::eq(r.first, "Ada");
    };
}

fn void a_command_takes_no_arguments_past_the_next_option() @test
{
    @with_commands({ "app", "--greet", "Ada", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        app.commands.update(app);

        test::eq(r.arg_count, 1);
    };
}

fn void a_command_runs_one_time_for_each_of_its_options() @test
{
    @with_commands({ "app", "--greet", "Ada", "--greet", "Grace" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        app.commands.update(app);

        test::eq(r.runs, 2);
    };
}

fn void a_command_does_not_run_when_its_option_is_absent() @test
{
    @with_commands({ "app", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        app.commands.update(app);

        test::eq(r.runs, 0);
    };
}

fn void a_queued_command_does_not_run_before_the_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        app.commands.queue("greet", { "Ada" });

        test::eq(r.runs, 0);
    };
}

fn void a_queued_command_runs_at_the_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });
        app.commands.queue("greet", { "Ada" });

        app.commands.update(app);

        test::eq(r.first, "Ada");
    };
}

fn void a_queued_command_runs_one_time() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });
        app.commands.queue("greet", {});
        app.commands.update(app);

        app.commands.update(app);

        test::eq(r.runs, 1);
    };
}

fn void the_queue_keeps_its_own_copy_of_the_arguments() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });
        char[3] text = { 'A', 'd', 'a' };
        app.commands.queue("greet", { (String)&text });
        text[0] = 'I';

        app.commands.update(app);

        test::eq(r.first, "Ada");
    };
}

fn void queued_commands_run_in_the_order_of_the_queue() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });
        app.commands.queue("greet", { "Ada" });
        app.commands.queue("greet", { "Grace" });

        app.commands.update(app);

        test::eq(r.first, "Grace");
    };
}

fn void a_queued_name_that_no_command_has_is_warned_about() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.queue("nope", {});

        app.commands.update(app);

        test::eq(heard.count("unknown option: nope"), 1);
    };
}

fn void a_command_that_was_unregistered_before_the_update_does_not_run() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });
        app.commands.queue("greet", {});
        app.commands.unregister("greet");

        app.commands.update(app);

        test::eq(r.runs, 0);
    };
}

<*
 A hook that counts its run and queues its own command again.

 @param [&inout] context : "a Recorder"
 @param [&inout] app
 @param [in] args
*>
fn void run_and_queue_again(void* context, app::Application* app, String[] args)
{
    commands::Recorder* r = context;
    r.runs++;
    app.commands.queue("again", {});
}

fn void a_command_that_a_command_queues_waits_for_the_next_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "again", .run = &run_and_queue_again, .context = &r });
        app.commands.queue("again", {});

        app.commands.update(app);

        test::eq(r.runs, 1);
    };
}

fn void a_command_that_a_command_queues_runs_at_the_next_update() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "again", .run = &run_and_queue_again, .context = &r });
        app.commands.queue("again", {});
        app.commands.update(app);

        app.commands.update(app);

        test::eq(r.runs, 2);
    };
}

fn void a_registered_command_runs_at_once_through_the_registry() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.register({ .name = "greet", .run = &commands::record, .context = &r });

        app.commands.registry.run(app, "greet", { "Ada" });

        test::eq(r.first, "Ada");
    };
}

fn void a_command_with_the_name_of_a_core_option_is_refused() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        bool registered = app.commands.register({ .name = "name", .run = &commands::record });

        test::eq(registered, false);
    };
}

fn void a_command_with_the_short_name_of_a_core_option_is_refused() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        bool registered = app.commands.register({ .name = "nickname", .short_name = "n", .run = &commands::record });

        test::eq(registered, false);
    };
}

fn void a_command_with_the_name_of_a_core_option_is_warned_about() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.register({ .name = "name", .run = &commands::record });

        test::eq(heard.count("Command 'name' is not registered"), 1);
    };
}

fn void a_command_that_is_refused_does_not_run() @test
{
    @with_commands({ "app", "--name", "Tested" }; app::Application* app, Heard* heard)
    {
        commands::Recorder r;
        app.commands.run(app, app.args);
        app.commands.register({ .name = "name", .run = &commands::record, .context = &r });

        app.commands.update(app);

        test::eq(r.runs, 0);
    };
}

fn void the_help_option_lists_a_registered_command() @test
{
    @with_commands({ "app", "--help" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);
        app.commands.register(
            { .name = "greet", .short_name = "g", .help = "Say hello: --greet [name]", .run = &commands::record }
        );

        app.commands.update(app);

        test::eq(heard.count("g, greet, Say hello: --greet [name]"), 1);
    };
}

fn void a_command_is_not_listed_with_no_help_on_the_command_line() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);
        app.commands.register({ .name = "greet", .help = "Say hello", .run = &commands::record });

        app.commands.update(app);

        test::eq(heard.count("Say hello"), 0);
    };
}

fn void an_unregistered_command_is_no_longer_found() @test
{
    @with_commands({ "app" }; app::Application* app, Heard* heard)
    {
        app.commands.register({ .name = "greet", .run = &commands::record });

        app.commands.unregister("greet");

        test::@error(app.commands.registry.find("greet"), NOT_FOUND);
    };
}

fn void the_name_option_names_the_window() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--name", "Tested" });

    test::eq(app.window.title, "Tested");
}

fn void the_window_option_sets_the_height() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "windowed" });

    test::eq(app.window.size.height, 600u);
}

fn void the_window_option_sets_the_window_mode() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "fullscreen" });

    test::eq(app.window.mode, platform::WindowMode.FULLSCREEN);
}

fn void the_window_option_reads_the_mode_in_any_letter_case() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "FullScreen" });

    test::eq(app.window.mode, platform::WindowMode.FULLSCREEN);
}

fn void the_window_option_with_an_unknown_mode_leaves_the_size_alone() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "sideways" });

    test::eq(app.window.size.width, 0u);
}

fn void the_window_option_with_part_of_a_modes_name_leaves_the_size_alone() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--window", "800", "600", "full" });

    test::eq(app.window.size.width, 0u);
}

fn void the_window_option_with_too_few_values_leaves_the_size_alone() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--window", "800", "600" });

    test::eq(app.window.size.width, 0u);
}

fn void the_dirs_option_sets_the_root() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems", "assets" });

    test::eq(app.dirs.root, "root");
}

fn void the_dirs_option_sets_the_gem_folder() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems", "assets" });

    test::eq(app.dirs.gem_folder, "gems");
}

fn void the_dirs_option_sets_the_asset_folder() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems", "assets" });

    test::eq(app.dirs.asset_folder, "assets");
}

fn void the_dirs_option_with_too_few_values_leaves_the_folders_alone() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--dirs", "root", "gems" });

    test::eq(app.dirs.root, "");
}

fn void the_help_option_lists_every_option_of_the_engine() @test
{
    @with_commands({ "app", "--help" }; app::Application* app, Heard* heard)
    {
        app.commands.run(app, app.args);

        app.commands.update(app);

        test::eq(
            heard.count(
                "--name"
            ) + heard.count(
                "--window"
            ) + heard.count(
                "--dirs"
            ) + heard.count(
                "--fps"
            ) + heard.count(
                "--frame-cap"
            ) + heard.count("--render-backend") + heard.count("headless,") + heard.count("--frames"),
            8
        );
    };
}

fn void the_frame_cap_option_sets_the_frames_per_second() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--frame-cap", "60" });

    test::eq(app.frame_cap, 60u);
}

fn void the_frame_cap_option_with_no_number_leaves_the_loop_uncapped() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--frame-cap", "fast" });

    test::eq(app.frame_cap, 0u);
}

fn void the_render_backend_option_sets_the_backend() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--render-backend", "vulkan" });

    test::eq(app.render_backend, graphics::Backend.VULKAN);
}

fn void the_render_backend_option_reads_the_name_in_any_letter_case() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--render-backend", "Metal" });

    test::eq(app.render_backend, graphics::Backend.METAL);
}

fn void the_render_backend_option_with_an_unknown_name_leaves_the_backend_alone() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--render-backend", "crayons" });

    test::eq(app.render_backend, graphics::Backend.NONE);
}

fn void the_headless_option_makes_the_app_headless() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--headless" });

    test::eq(app.headless, true);
}

fn void the_frames_option_sets_the_frame_limit() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--frames", "600" });

    test::eq(app.frame_limit, 600UL);
}

fn void the_frames_option_with_no_number_sets_no_limit() @test
{
    app::Application app;

    app.commands.run(&app, { "app", "--frames" });

    test::eq(app.frame_limit, 0UL);
}
