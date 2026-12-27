<*
 The app: its command line, its frame, its lifecycle and its warm reloads.
 Where a test needs a platform, it implements the platform Api the way a
 platform gem would.
*>
module magic::tests::app;
import magic, magic::tests::gems;

const String[] NO_OPTIONS = support::NO_OPTIONS;

fn void run_answers_zero_when_the_platform_stops() @test
{
	support::@with_machine(; Machine* machine)
	{
		App app;

		int code = app.run(NO_OPTIONS, machine);

		test::eq(code, 0);
	};
}

fn void run_answers_one_when_the_app_fails() @test
{
	support::@with_machine(; Machine* machine)
	{
		machine.fails_on_start = true;
		App app;

		int code = app.run(NO_OPTIONS, machine);

		test::eq(code, 1);
	};
}

fn void run_starts_the_program_once() @test
{
	support::@with_machine(; Machine* machine)
	{
		App app;

		app.run(NO_OPTIONS, machine);

		test::eq(machine.starts, (usz)1);
	};
}

fn void run_exits_the_program_once() @test
{
	support::@with_machine(; Machine* machine)
	{
		App app;

		app.run(NO_OPTIONS, machine);

		test::eq(machine.exits, (usz)1);
	};
}

fn void run_leaves_the_app_closed() @test
{
	support::@with_machine(; Machine* machine)
	{
		App app;

		app.run(NO_OPTIONS, machine);

		test::eq(app.state, app::State.UNINITIALIZED);
	};
}

fn void open_allocates_from_the_backing_allocator_on_init_installed() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		test::gt(machine.backing.acquired, 0);
	};
}

fn void close_frees_everything_open_allocated() @test
{
	support::@with_machine({ gems::HOT }; Machine* machine)
	{
		App app;
		app.open(NO_OPTIONS, machine);

		app.close();

		test::eq(machine.backing.live, 0);
	};
}

fn void open_initializes_the_program_before_anything_is_loaded() @test
{
	support::@with_app(NO_OPTIONS, { gems::HOT }; App* app, Machine* machine)
	{
		test::eq(machine.gems_at_init, 0);
	};
}

fn void open_sets_the_platform_up() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		test::eq(machine.calls.count("setup"), 1);
	};
}

fn void open_starts_the_renderer_once_the_platform_is_up() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		test::eq(machine.calls.at(0), "setup");
		test::eq(machine.calls.at(1), "init VULKAN");
	};
}

fn void close_shuts_the_renderer_down_before_the_platform() @test
{
	support::@with_machine(; Machine* machine)
	{
		App app;
		app.open(NO_OPTIONS, machine);

		app.close();

		test::eq(machine.calls.at(2), "shutdown");
		test::eq(machine.calls.at(3), "cleanup");
	};
}

fn void a_frame_is_drawn_between_its_begin_and_end() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;

		support::frame_at(app, machine, 1000);

		test::eq(machine.calls.at(2), "begin_frame");
		test::eq(machine.calls.at(3), "draw_frame 0.000000");
		test::eq(machine.calls.at(4), "end_frame");
	};
}

fn void a_frame_is_drawn_with_the_time_since_the_last() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;
		support::frame_at(app, machine, 1000);

		support::frame_at(app, machine, 1016);

		test::eq(machine.calls.count("draw_frame 16.000000"), 1);
	};
}

fn void a_frame_the_renderer_skips_is_not_drawn() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;
		machine.skips_frames = true;

		support::frame_at(app, machine, 1000);

		test::eq(machine.calls.count("draw_frame") + machine.calls.count("end_frame"), 0);
	};
}

fn void a_frame_takes_the_platforms_input() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;
		app.platform.state.input.keyboard[KeyCode.SPACE.ordinal] = 1;

		support::frame_at(app, machine, 1000);

		test::eq(app.input.is_key_pressed(SPACE), true);
	};
}

fn void the_fps_option_reports_the_apps_frames() @test
{
	support::@with_app({ "app", "--fps", "0" }; App* app, Machine* machine)
	{
		machine.running = true;
		support::frame_at(app, machine, 1000);

		support::frame_at(app, machine, 1016);

		test::eq(machine.heard.count("FPS: "), 1);
	};
}

fn void open_leaves_the_app_running() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		test::eq(app.state, app::State.RUNNING);
	};
}

fn void an_exit_request_makes_the_app_exit() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.events.fire(null, { .code = APP_REQUEST_EXIT });

		test::eq(app.state, app::State.EXITING);
	};
}

fn void the_app_exits_when_the_platform_stops() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		(void)app.update();

		test::eq(app.state, app::State.EXITING);
	};
}

fn void update_answers_false_once_the_app_is_exiting() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.events.fire(null, { .code = APP_REQUEST_EXIT });

		bool? running = app.update();

		test::eq(running ?? true, false);
	};
}

fn void update_fails_in_the_error_state() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.state = ERROR;

		bool? running = app.update();

		test::@error(running, app::FAILED);
	};
}

fn void every_frame_updates_the_program_once() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;

		support::frame_at(app, machine, 1000);
		support::frame_at(app, machine, 1016);

		test::eq(machine.updates, (usz)2);
	};
}

fn void the_first_frame_runs_no_fixed_updates() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;

		support::frame_at(app, machine, 1000);

		test::eq(machine.fixed_updates, (usz)0);
	};
}

fn void a_long_frame_runs_one_fixed_update_per_fixed_step() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;
		support::frame_at(app, machine, 1000);

		support::frame_at(app, machine, 1000 + 3.5 * chrono::FIXED_DT);

		test::eq(machine.fixed_updates, (usz)3);
	};
}

fn void a_short_frame_carries_its_time_to_the_next_fixed_step() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;
		support::frame_at(app, machine, 1000);
		support::frame_at(app, machine, 1000 + 0.6 * chrono::FIXED_DT);

		support::frame_at(app, machine, 1000 + 1.2 * chrono::FIXED_DT);

		test::eq(machine.fixed_updates, (usz)1);
	};
}

fn void platform_events_reach_the_program() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;
		machine.pending_events = 2;

		support::frame_at(app, machine, 1000);

		test::eq(machine.events, (usz)2);
	};
}

fn void events_queued_in_a_frame_are_delivered_by_its_end() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		machine.running = true;
		app.events.queue(null, { .code = WINDOW_OPENED });

		support::frame_at(app, machine, 1000);

		test::eq(machine.events, (usz)1);
	};
}

fn void the_command_line_overrides_on_init() @test
{
	support::@with_machine(; Machine* machine)
	{
		machine.name_on_init = "FromInit";
		App app;

		app.open({ "app", "--name", "FromCommandLine" }, machine);
		defer app.close();

		test::eq(app.name, "FromCommandLine");
	};
}

fn void a_warm_reload_reads_the_command_line_again() @test
{
	support::@with_app({ "app", "--name", "Warm" }; App* app, Machine* machine)
	{
		app.name = "Changed";

		app.warm_reload();

		test::eq(app.name, "Warm");
	};
}

// Warm reloads: closing the app and opening it again, in place.

fn void a_warm_reload_request_marks_the_app_reloading() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.request_warm_reload("the test asked for one");

		test::eq(app.state, app::State.RELOADING);
	};
}

fn void update_answers_false_once_a_warm_reload_is_due() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.request_warm_reload("the test asked for one");

		bool? running = app.update();

		test::eq(running ?? true, false);
	};
}

fn void a_warm_reload_request_is_ignored_while_the_app_is_closed() @test
{
	App app;

	app.request_warm_reload("nothing is open");

	test::eq(app.state, app::State.UNINITIALIZED);
}

fn void a_warm_reload_leaves_the_app_running() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.request_warm_reload("the test asked for one");

		app.warm_reload();

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void a_warm_reload_is_counted() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.warm_reload();

		test::eq(app.warm_reloads, 1u);
	};
}

fn void a_warm_reload_exits_the_program() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.warm_reload();

		test::eq(machine.exits, (usz)1);
	};
}

fn void a_warm_reload_starts_the_program_again() @test
{
	support::@with_app(; App* app, Machine* machine)
	{
		app.warm_reload();

		test::eq(machine.starts, (usz)2);
	};
}

fn void a_warm_reload_leaks_nothing() @test
{
	support::@with_app(NO_OPTIONS, { gems::HOT }; App* app, Machine* machine)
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
		machine.warm_reload_on_start = true;
		App app;

		app.run(NO_OPTIONS, machine);

		test::eq(machine.starts, (usz)2);
	};
}

fn void run_answers_zero_after_a_warm_reload() @test
{
	support::@with_machine(; Machine* machine)
	{
		machine.warm_reload_on_start = true;
		App app;

		int code = app.run(NO_OPTIONS, machine);

		test::eq(code, 0);
	};
}
