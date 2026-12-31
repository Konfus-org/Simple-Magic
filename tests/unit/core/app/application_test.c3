<* Tests of the app: its command line, its frame, its lifecycle and its warm reload. *>
module magic::tests::app;
import magic, magic::tests::gems;

// --- Constants and faults ---

const String[] NO_OPTIONS = support::NO_OPTIONS;

// --- Public API ---

fn void run_answers_zero_when_the_platform_stops() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;

        int code = app.run(NO_OPTIONS, machine.config());

        test::eq(code, 0);
    };
}

fn void run_answers_one_when_the_app_fails() @test
{
    support::@with_machine(; Machine* machine)
    {
        machine.fails_on_init = true;
        app::Application app;

        int code = app.run(NO_OPTIONS, machine.config());

        test::eq(code, 1);
    };
}

fn void run_initializes_the_program_once() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;

        app.run(NO_OPTIONS, machine.config());

        test::eq(machine.inits, (usz)1);
    };
}

fn void run_exits_the_program_once() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;

        app.run(NO_OPTIONS, machine.config());

        test::eq(machine.exits, (usz)1);
    };
}

fn void run_leaves_the_app_closed() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;

        app.run(NO_OPTIONS, machine.config());

        test::eq(app.state, app::State.UNINITIALIZED);
    };
}

fn void open_allocates_from_the_backing_allocator_of_the_config() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        test::gt(machine.backing.acquired, 0);
    };
}

fn void close_frees_everything_open_allocated() @test
{
    support::@with_machine({ gems::HOT }; Machine* machine)
    {
        app::Application app;
        app.open(NO_OPTIONS, machine.config());

        app.close();

        test::eq(machine.backing.live, 0);
    };
}

fn void open_initializes_the_program_after_the_gems_load() @test
{
    support::@with_app(NO_OPTIONS, { gems::HOT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.gems_at_init, 1);
    };
}

fn void the_program_hears_no_event_before_on_init() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;
        machine.app = &app;
        machine.fires_on_open = true;

        app.open(NO_OPTIONS, machine.config());
        defer app.close();

        test::eq(machine.events_at_init, (usz)0);
    };
}

fn void open_sets_the_platform_up() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        test::eq(machine.calls.count("open_window"), 1);
    };
}

fn void open_gives_the_window_the_name_of_the_app() @test
{
    support::@with_app({ "app", "--name", "Tested" }; app::Application* app, Machine* machine)
    {
        support::check_title(app, "Tested", 0);
    };
}

fn void the_title_gets_the_frame_rate_after_a_second() @test
{
    support::@with_app({ "app", "--name", "Tested" }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        support::frame_at(app, machine, 1000);
        support::frame_at(app, machine, 1500);
        test::eq(machine.calls.count("apply_window"), 0);

        support::frame_at(app, machine, 2000);

        support::check_title(app, "Tested", 2);
        test::eq(machine.calls.count("apply_window"), 1);

        support::frame_at(app, machine, 2500);
        test::eq(machine.calls.count("apply_window"), 1);
    };
}

fn void a_headless_app_writes_no_title() @test
{
    support::@with_app({ "app", "--headless" }; app::Application* app, Machine* machine)
    {
        support::frame_at(app, machine, 1000);

        support::frame_at(app, machine, 2000);

        test::eq(machine.calls.count("apply_window"), 0);
    };
}

fn void open_starts_the_renderer_once_the_platform_is_up() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        test::eq(machine.calls.at(0), "open_window");
        test::eq(machine.calls.at(1), "init NONE");
    };
}

fn void close_shuts_the_renderer_down_before_the_platform() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;
        app.open(NO_OPTIONS, machine.config());

        app.close();

        test::eq(machine.calls.at(2), "shutdown");
        test::eq(machine.calls.at(3), "close_window");
    };
}

fn void a_frame_is_drawn_between_its_begin_and_present() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;

        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.at(2), "begin_frame");
        test::eq(machine.calls.at(3), "draw_frame 0.000000");
        test::eq(machine.calls.at(4), "present");
    };
}

fn void a_frame_is_drawn_with_the_time_since_the_last() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        support::frame_at(app, machine, 1000);

        support::frame_at(app, machine, 1016);

        test::eq(machine.calls.count("draw_frame 16.000000"), 1);
    };
}

fn void a_frame_the_renderer_skips_is_not_drawn() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        machine.skips_frames = true;

        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("draw_frame") + machine.calls.count("present"), 0);
    };
}

fn void a_frame_takes_the_platforms_input() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        machine.input.keyboard[platform::KeyCode.SPACE.ordinal] = 1;

        support::frame_at(app, machine, 1000);

        test::eq(app.input.is_key_pressed(SPACE), true);
    };
}

fn void the_render_backend_option_chooses_what_the_renderer_starts_with() @test
{
    support::@with_app({ "app", "--render-backend", "metal" }; app::Application* app, Machine* machine)
    {
        test::eq(machine.calls.count("init METAL"), 1);
    };
}

fn void a_headless_app_sets_up_no_window_and_no_renderer() @test
{
    support::@with_app({ "app", "--headless" }; app::Application* app, Machine* machine)
    {
        test::eq(machine.calls.count("open_window") + machine.calls.count("init"), 0);
    };
}

fn void a_headless_app_keeps_running_with_no_window() @test
{
    support::@with_app({ "app", "--headless" }; app::Application* app, Machine* machine)
    {
        support::frame_at(app, machine, 1000);

        test::eq(app.state, app::State.RUNNING);
    };
}

fn void a_headless_app_draws_nothing() @test
{
    support::@with_app({ "app", "--headless" }; app::Application* app, Machine* machine)
    {
        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("begin_frame"), 0);
    };
}

fn void a_headless_app_still_updates_the_program() @test
{
    support::@with_app({ "app", "--headless" }; app::Application* app, Machine* machine)
    {
        support::frame_at(app, machine, 1000);

        test::eq(machine.updates, (usz)1);
    };
}

fn void the_config_can_ask_for_a_headless_app() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Config config = machine.config();
        config.headless = true;
        app::Application app;

        app.open(NO_OPTIONS, config);
        defer app.close();

        test::eq(machine.calls.count("open_window"), 0);
    };
}

fn void the_app_exits_once_its_frame_limit_is_run() @test
{
    support::@with_app({ "app", "--headless", "--frames", "2" }; app::Application* app, Machine* machine)
    {
        support::frame_at(app, machine, 1000);
        support::frame_at(app, machine, 1016);

        test::eq(app.state, app::State.EXITING);
    };
}

fn void the_app_runs_on_until_its_frame_limit() @test
{
    support::@with_app({ "app", "--headless", "--frames", "2" }; app::Application* app, Machine* machine)
    {
        support::frame_at(app, machine, 1000);

        test::eq(app.state, app::State.RUNNING);
    };
}

fn void run_runs_exactly_its_frame_limit() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Application app;

        app.run({ "app", "--headless", "--frames", "5" }, machine.config());

        test::eq(machine.updates, (usz)5);
    };
}

fn void a_capped_frame_sleeps_off_what_is_left_of_it() @test
{
    support::@with_app({ "app", "--frame-cap", "100" }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        machine.tick = 4; // The frame takes 4 of its 10 milliseconds.

        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("sleep 6.000000"), 1);
    };
}

fn void a_capped_frame_that_ran_long_does_not_sleep() @test
{
    support::@with_app({ "app", "--frame-cap", "100" }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        machine.tick = 12;

        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("sleep"), 0);
    };
}

fn void a_frame_that_is_not_drawn_sleeps() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        machine.skips_frames = true;

        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("sleep 16.666667"), 1);
    };
}

fn void a_frame_that_is_not_drawn_keeps_a_lower_cap() @test
{
    support::@with_app({ "app", "--frame-cap", "10" }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        machine.skips_frames = true;

        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("sleep 100.000000"), 1);
    };
}

fn void a_headless_frame_does_not_sleep() @test
{
    support::@with_app({ "app", "--headless" }; app::Application* app, Machine* machine)
    {
        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("sleep"), 0);
    };
}

fn void a_frame_shows_the_update_of_its_turn() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;

        support::frame_at(app, machine, 1000);

        test::eq(machine.updates_at_draw, (usz)1);
    };
}

fn void an_app_that_exits_in_a_turn_draws_no_more() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        app.events.queue(null, { .code = APP_REQUEST_EXIT });

        support::frame_at(app, machine, 1000);

        test::eq(app.state, app::State.EXITING);
        test::eq(machine.updates_at_draw, (usz)0);
        test::eq(machine.calls.count("sleep"), 0);
    };
}

fn void an_uncapped_frame_does_not_sleep() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        machine.tick = 4;

        support::frame_at(app, machine, 1000);

        test::eq(machine.calls.count("sleep"), 0);
    };
}

fn void the_fps_command_reports_the_apps_frames() @test
{
    support::@with_app(NO_OPTIONS; app::Application* app, Machine* machine)
    {
        machine.running = true;
        support::frame_at(app, machine, 1000);
        app.commands.queue.push("fps", {});

        support::frame_at(app, machine, 1016);

        test::eq(machine.heard.count("FPS: 62.5"), 1);
    };
}

fn void open_leaves_the_app_running() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        test::eq(app.state, app::State.RUNNING);
    };
}

fn void an_exit_request_makes_the_app_exit() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.events.fire(null, { .code = APP_REQUEST_EXIT });

        test::eq(app.state, app::State.EXITING);
    };
}

fn void the_app_exits_when_the_platform_stops() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        (void)app.try_update();

        test::eq(app.state, app::State.EXITING);
    };
}

fn void update_answers_false_once_the_app_is_exiting() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.events.fire(null, { .code = APP_REQUEST_EXIT });

        bool? running = app.try_update();

        test::eq(running ?? true, false);
    };
}

fn void update_fails_in_the_error_state() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.state = ERROR;

        bool? running = app.try_update();

        test::@error(running, app::FAILED);
        test::eq(machine.heard.count("Encountered an error! Shutting down..."), 1);
    };
}

fn void every_frame_updates_the_program_once() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;

        support::frame_at(app, machine, 1000);
        support::frame_at(app, machine, 1016);

        test::eq(machine.updates, (usz)2);
    };
}

fn void the_first_frame_runs_no_fixed_updates() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;

        support::frame_at(app, machine, 1000);

        test::eq(machine.fixed_updates, (usz)0);
    };
}

fn void a_long_frame_runs_one_fixed_update_per_fixed_step() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        support::frame_at(app, machine, 1000);

        support::frame_at(app, machine, 1000 + 3.5 * chrono::FIXED_DT);

        test::eq(machine.fixed_updates, (usz)3);
    };
}

fn void a_short_frame_carries_its_time_to_the_next_fixed_step() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        support::frame_at(app, machine, 1000);
        support::frame_at(app, machine, 1000 + 0.6 * chrono::FIXED_DT);

        support::frame_at(app, machine, 1000 + 1.2 * chrono::FIXED_DT);

        test::eq(machine.fixed_updates, (usz)1);
    };
}

fn void the_events_of_a_gem_reach_the_program_in_the_same_frame() @test
{
    support::@with_app(NO_OPTIONS, { gems::POLLER }; app::Application* app, Machine* machine)
    {
        machine.running = true;

        support::frame_at(app, machine, 1000);

        test::eq(machine.events, (usz)1);
    };
}

fn void events_queued_in_a_frame_are_delivered_by_its_end() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        app.events.queue(null, { .code = WINDOW_OPENED });

        support::frame_at(app, machine, 1000);

        test::eq(machine.events, (usz)1);
    };
}

fn void a_warm_reload_keeps_the_config() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Config config = machine.config();
        config.name = "FromConfig";
        app::Application app;
        app.open(NO_OPTIONS, config);
        defer app.close();

        app.warm_reload();

        test::eq(app.name, "FromConfig");
    };
}

fn void the_command_line_overrides_the_config() @test
{
    support::@with_machine(; Machine* machine)
    {
        app::Config config = machine.config();
        config.name = "FromConfig";
        app::Application app;

        app.open({ "app", "--name", "FromCommandLine" }, config);
        defer app.close();

        test::eq(app.name, "FromCommandLine");
    };
}

fn void a_warm_reload_reads_the_command_line_again() @test
{
    support::@with_app({ "app", "--name", "Warm" }; app::Application* app, Machine* machine)
    {
        app.name = "Changed";

        app.warm_reload();

        test::eq(app.name, "Warm");
    };
}

fn void a_warm_reload_request_marks_the_app_reloading() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.request_warm_reload("the test asked for one");

        test::eq(app.state, app::State.RELOADING);
    };
}

fn void update_answers_false_once_a_warm_reload_is_due() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.request_warm_reload("the test asked for one");

        bool? running = app.try_update();

        test::eq(running ?? true, false);
    };
}

fn void a_warm_reload_request_is_ignored_while_the_app_is_closed() @test
{
    app::Application app;

    app.request_warm_reload("nothing is open");

    test::eq(app.state, app::State.UNINITIALIZED);
}

fn void a_warm_reload_leaves_the_app_running() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.request_warm_reload("the test asked for one");

        app.warm_reload();

        test::eq(app.state, app::State.RUNNING);
        test::eq(machine.heard.count("Warm reload: closing the app to open it again."), 1);
    };
}

fn void a_warm_reload_exits_the_program() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.warm_reload();

        test::eq(machine.exits, (usz)1);
    };
}

fn void a_warm_reload_initializes_the_program_again() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.warm_reload();

        test::eq(machine.inits, (usz)2);
    };
}

fn void a_sink_from_on_open_gets_the_lines_of_a_warm_reload() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.warm_reload();
        sz before = machine.heard.len();

        app.log.info("again");

        // One time, because the log of the new app has only the sinks that it got.
        test::eq(machine.heard.len(), before + 1);
    };
}

fn void a_warm_reload_leaks_nothing() @test
{
    support::@with_app(NO_OPTIONS, { gems::HOT }; app::Application* app, Machine* machine)
    {
        sz after_open = machine.backing.live;

        app.warm_reload();

        test::eq(machine.backing.live, after_open);
    };
}

fn void run_carries_on_after_a_warm_reload() @test
{
    support::@with_machine(; Machine* machine)
    {
        machine.warm_reload_on_init = true;
        app::Application app;

        app.run(NO_OPTIONS, machine.config());

        test::eq(machine.inits, (usz)2);
    };
}

fn void run_answers_zero_after_a_warm_reload() @test
{
    support::@with_machine(; Machine* machine)
    {
        machine.warm_reload_on_init = true;
        app::Application app;

        int code = app.run(NO_OPTIONS, machine.config());

        test::eq(code, 0);
    };
}

fn void the_first_frame_warns_about_an_option_that_no_command_has() @test
{
    support::@with_app({ "app", "--bogus" }; app::Application* app, Machine* machine)
    {
        (void)app.try_update();

        test::eq(machine.heard.count("unknown option: bogus"), 1);
    };
}

fn void a_queued_command_runs_in_the_frame() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        cli::Recorder r;
        app.commands.registry.register((cli::Command){ .name = "greet" }.bind(&r, &cli::record), &app.log);
        app.commands.queue.push("greet", { "Ada" });

        (void)app.try_update();

        test::eq(r.runs, 1);
    };
}

fn void close_frees_a_queued_command_that_did_not_run() @test
{
    support::@with_machine({}; Machine* machine)
    {
        app::Application app;
        app.open({ "app" }, machine.config());
        app.commands.queue.push("greet", { "Ada" });

        app.close();

        test::eq(machine.heard.count("Memory leak"), 0);
    };
}

fn void a_line_of_the_app_goes_to_the_log_file_with_its_name() @test
{
    support::@with_app({ "app", "--name", "Tested" }; app::Application* app, Machine* machine)
    {
        app.log.info("hello");

        test::eq(machine.calls.count("write_file ./logs/Tested_2024-02-29.log"), 1);
    };
}

fn void the_log_file_gets_a_warning_about_an_option_before_the_name() @test
{
    support::@with_app({ "app", "--dirs", "x", "--name", "Tested" }; app::Application* app, Machine* machine)
    {
        // Only a write to the file has the text. The app keeps its root, so the file must be there too.
        test::eq(machine.calls.count("--dirs needs 3 values"), 1);
        test::@check(machine.calls.count("write_file ./logs/Tested_") > 0, "the file is in a different folder");
        test::eq(machine.calls.count("logs/Magic"), 0);
        test::eq(machine.heard.count("--dirs needs 3 values"), 1); // The sink of `on_open` gets it too.
    };
}

fn void the_log_file_is_in_the_folder_of_the_command_line() @test
{
    support::@with_app({ "app", "--dirs", "there", "gems", "assets" }; app::Application* app, Machine* machine)
    {
        app.log.info("hello");

        test::@check(machine.calls.count("write_file there/logs/") > 0, "the file is in a different folder");
    };
}

fn void the_log_file_gets_the_lines_of_the_gems_that_load() @test
{
    support::@with_app(NO_OPTIONS, { gems::HOT }; app::Application* app, Machine* machine)
    {
        test::eq(machine.calls.count("hot: loaded, load 1"), 1); // Only a write to the file has the text.
    };
}

fn void close_writes_the_leak_report_to_the_log_file() @test
{
    support::@with_machine({}; Machine* machine)
    {
        app::Application app;
        app.open(NO_OPTIONS, machine.config());
        // One tag is adrift but the total balances, because a total that does not balance stops the test.
        app.memory.usage.tagged[memory::Tag.TEXTURE.ordinal].allocated += 7;

        app.close();

        test::eq(machine.calls.count("TEXTURE: 7 bytes allocated"), 1); // Only a write to the file has the text.
    };
}

fn void close_does_not_read_the_name_after_on_exit() @test
{
    support::@with_machine({}; Machine* machine)
    {
        machine.loses_name_on_exit = true;
        app::Application app;
        app.open({ "app" }, machine.config());

        app.close();

        test::eq(machine.exits, (usz)1);
    };
}

fn void close_does_not_read_a_name_whose_gem_is_gone() @test
{
    support::@with_machine({}; Machine* machine)
    {
        app::Application app;
        app.open({ "app" }, machine.config());
        // No memory is at this address, as when a gem gave the name and then unloaded.
        app.name = (String)((char*)(uptr)8)[:4];

        app.close();

        test::eq(machine.exits, (usz)1);
    };
}

fn void close_window_shuts_the_renderer_down_first() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        app.close_window();

        test::eq(machine.calls.at(2), "shutdown");
        test::eq(machine.calls.at(3), "close_window");
    };
}

fn void a_program_with_no_hook_runs() @test
{
    support::@with_machine(; Machine* machine)
    {
        Idle idle;
        app::Config config = machine.config();
        config.hooks = &idle;
        machine.running = true;
        app::Application app;
        app.open(support::NO_OPTIONS, config);
        defer app.close();

        support::frame_at(&app, machine, 0);
        support::frame_at(&app, machine, 100);

        test::eq(app.state, app::State.RUNNING);
    };
}

fn void a_frame_closes_the_library_of_a_gem_that_unloaded() @test
{
    support::@with_app(libraries: { tests::gems::WARM }; app::Application* app, Machine* machine)
    {
        machine.running = true;
        app.gems.unload(app.gems.find("warm"));
        test::eq(machine.calls.count("close_library"), 0);

        support::frame_at(app, machine, 0);

        test::eq(machine.calls.count("close_library"), 1);
    };
}

fn void the_app_handles_a_request_to_exit() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        test::eq(app.events.fire(null, { .code = APP_REQUEST_EXIT }), true);
    };
}

fn void a_frame_of_exactly_one_fixed_step_runs_one_fixed_update() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        machine.running = true;
        support::frame_at(app, machine, 1000);
        app.frame.accumulator = chrono::FIXED_DT; // Not from the clock, whose difference is not exact.

        support::frame_at(app, machine, 1000);

        test::eq(machine.fixed_updates, (usz)1);
    };
}

// --- Private API ---

<* A program with no hook. *>
struct Idle (app::Hooks)
{
    int unused;
}
