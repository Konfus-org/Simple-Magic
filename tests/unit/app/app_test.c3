<*
 The app: its command line, its frame, its lifecycle and its warm reloads.
 Where a test needs a platform, it implements the platform Api the way a
 platform gem would.
*>
module magic::tests::app;
import magic;

const String[] NO_GEMS = support::NO_GEMS;

// A platform that keeps running, on a clock the test sets.
Millis fake_now;
usz fake_events;

fn Millis fake_timestamp() => fake_now;

<* @param [&out] state *>
fn bool keep_running(platform::State* state) => true;

<* @param [&out] out *>
fn bool poll_fake_event(Event* out)
{
	if (fake_events == 0) return false;
	fake_events--;
	*out = { .code = WINDOW_OPENED };
	return true;
}

<*
 @param [&inout] app
*>
fn void use_fake_platform(App* app)
{
	fake_now = 0;
	fake_events = 0;
	app.platform.api.pump = &keep_running;
	app.platform.api.timestamp = &fake_timestamp;
	app.platform.api.poll_event = &poll_fake_event;
}

<*
 Pump one frame at `now`, failing the test if the frame fails.

 @param [&inout] app
*>
fn void frame_at(App* app, Millis now)
{
	fake_now = now;
	if (catch err = app.pump()) test::@check(false, "the frame failed: %s", err);
}

fn void run_answers_zero_when_the_platform_stops() @test
{
	App app;

	int code = app.run(NO_GEMS);

	test::eq(code, 0);
}

fn void run_starts_the_program_once() @test
{
	App app;
	CountingHooks hooks;

	app.run(NO_GEMS, &hooks);

	test::eq(hooks.starts, (usz)1);
}

fn void run_exits_the_program_once() @test
{
	App app;
	CountingHooks hooks;

	app.run(NO_GEMS, &hooks);

	test::eq(hooks.exits, (usz)1);
}

fn void run_leaves_the_app_closed() @test
{
	App app;

	app.run(NO_GEMS);

	test::eq(app.state, app::State.UNINITIALIZED);
}

fn void close_frees_everything_open_allocated() @test
{
	support::@reset_ambient_after_test();
	Ledger ledger;
	memory::use(&ledger);
	defer memory::use(null);
	App app;
	app.open(NO_GEMS);

	app.close();

	test::eq(ledger.usage.total.live(), 0);
}

fn void the_name_option_names_the_app() @test
{
	support::@with_app({ "app", "--name", "Tested" }; App* app)
	{
		test::eq(app.name, "Tested");
	};
}

fn void the_name_option_names_the_window() @test
{
	support::@with_app({ "app", "--name", "Tested" }; App* app)
	{
		test::eq(app.platform.state.name, "Tested");
	};
}

fn void the_window_option_sizes_the_window() @test
{
	support::@with_app({ "app", "--window", "800", "600", "windowed" }; App* app)
	{
		test::eq(app.platform.state.window.size.width, 800u);
		test::eq(app.platform.state.window.size.height, 600u);
	};
}

fn void the_window_option_sets_the_window_mode() @test
{
	support::@with_app({ "app", "--window", "800", "600", "fullscreen" }; App* app)
	{
		test::eq(app.platform.state.window.mode, WindowMode.FULLSCREEN);
	};
}

fn void the_window_option_reads_the_mode_in_any_case() @test
{
	support::@with_app({ "app", "--window", "800", "600", "FullScreen" }; App* app)
	{
		test::eq(app.platform.state.window.mode, WindowMode.FULLSCREEN);
	};
}

fn void an_unknown_window_mode_leaves_the_window_as_it_was() @test
{
	support::@with_app({ "app", "--window", "800", "600", "sideways" }; App* app)
	{
		test::eq(app.platform.state.window.size.width, 0u);
	};
}

fn void the_dirs_option_sets_the_folders() @test
{
	support::@with_app({ "app", "--dirs", "root", "", "assets" }; App* app)
	{
		test::eq(app.dirs.root, "root");
		test::eq(app.dirs.gem_folder, "");
		test::eq(app.dirs.asset_folder, "assets");
	};
}

fn void the_command_line_overrides_on_init() @test
{
	CountingHooks hooks = { .name_on_init = "FromInit" };

	support::@with_app({ "app", "--name", "FromCommandLine" }, &hooks; App* app)
	{
		test::eq(app.name, "FromCommandLine");
	};
}

fn void open_leaves_the_app_running() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		test::eq(app.state, app::State.RUNNING);
	};
}

fn void an_exit_request_makes_the_app_exit() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		app.events.fire(null, { .code = APP_REQUEST_EXIT });

		test::eq(app.state, app::State.EXITING);
	};
}

fn void the_app_exits_when_the_platform_stops() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		(void)app.pump();

		test::eq(app.state, app::State.EXITING);
	};
}

fn void pump_answers_false_once_the_app_is_exiting() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		app.events.fire(null, { .code = APP_REQUEST_EXIT });

		bool? running = app.pump();

		test::eq(running ?? true, false);
	};
}

fn void pump_fails_in_the_error_state() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		app.state = ERROR;

		bool? running = app.pump();

		test::@error(running, app::FAILED);
	};
}

fn void every_frame_updates_the_program_once() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		use_fake_platform(app);

		frame_at(app, 1000);
		frame_at(app, 1016);

		test::eq(hooks.updates, (usz)2);
	};
}

fn void the_first_frame_runs_no_fixed_updates() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		use_fake_platform(app);

		frame_at(app, 1000);

		test::eq(hooks.fixed_updates, (usz)0);
	};
}

fn void a_long_frame_runs_one_fixed_update_per_fixed_step() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		use_fake_platform(app);
		frame_at(app, 1000);

		frame_at(app, 1000 + 3.5 * chrono::FIXED_DT);

		test::eq(hooks.fixed_updates, (usz)3);
	};
}

fn void a_short_frame_carries_its_time_to_the_next_fixed_step() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		use_fake_platform(app);
		frame_at(app, 1000);
		frame_at(app, 1000 + 0.6 * chrono::FIXED_DT);

		frame_at(app, 1000 + 1.2 * chrono::FIXED_DT);

		test::eq(hooks.fixed_updates, (usz)1);
	};
}

fn void platform_events_reach_the_program() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		use_fake_platform(app);
		fake_events = 2;

		frame_at(app, 1000);

		test::eq(hooks.events, (usz)2);
	};
}

fn void events_queued_in_a_frame_are_delivered_by_its_end() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		use_fake_platform(app);
		app.events.queue(null, { .code = WINDOW_OPENED });

		frame_at(app, 1000);

		test::eq(hooks.events, (usz)1);
	};
}

fn void a_sent_command_runs() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		String[] args = { "Sent" };

		app.events.fire(null, { .code = COMMAND_SENT, .data.command = { .code = NAME, .args = args } });

		test::eq(app.name, "Sent");
	};
}

// Warm reloads: closing the app and opening it again, in place.

fn void a_warm_reload_request_marks_the_app_reloading() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		app.request_warm_reload("the test asked for one");

		test::eq(app.state, app::State.RELOADING);
	};
}

fn void pump_answers_false_once_a_warm_reload_is_due() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		app.request_warm_reload("the test asked for one");

		bool? running = app.pump();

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
	support::@with_app(NO_GEMS; App* app)
	{
		app.request_warm_reload("the test asked for one");

		app.warm_reload();

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void a_warm_reload_is_counted() @test
{
	support::@with_app(NO_GEMS; App* app)
	{
		app.warm_reload();

		test::eq(app.warm_reloads, 1u);
	};
}

fn void a_warm_reload_reads_the_command_line_again() @test
{
	support::@with_app({ "app", "--name", "Warm" }; App* app)
	{
		app.warm_reload();

		test::eq(app.name, "Warm");
	};
}

fn void a_warm_reload_exits_the_program() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		app.warm_reload();

		test::eq(hooks.exits, (usz)1);
	};
}

fn void a_warm_reload_starts_the_program_again() @test
{
	CountingHooks hooks;
	support::@with_app(NO_GEMS, &hooks; App* app)
	{
		app.warm_reload();

		test::eq(hooks.starts, (usz)2);
	};
}

fn void a_warm_reload_leaks_nothing() @test
{
	support::@reset_ambient_after_test();
	Ledger ledger;
	memory::use(&ledger);
	defer memory::use(null);
	App app;
	app.open(NO_GEMS);
	defer app.close();
	sz after_open = ledger.usage.total.live();

	app.warm_reload();

	test::eq(ledger.usage.total.live(), after_open);
}

fn void run_carries_on_after_a_warm_reload() @test
{
	App app;
	CountingHooks hooks = { .warm_reload_on_start = true };

	app.run(NO_GEMS, &hooks);

	test::eq(hooks.starts, (usz)2);
}

fn void run_answers_zero_after_a_warm_reload() @test
{
	App app;
	CountingHooks hooks = { .warm_reload_on_start = true };

	int code = app.run(NO_GEMS, &hooks);

	test::eq(code, 0);
}
