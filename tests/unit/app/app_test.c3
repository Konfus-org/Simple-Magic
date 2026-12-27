<*
 The app: its command line, its frame, its lifecycle and its warm reloads.
 Where a test needs a platform, it implements the platform Api the way a
 platform gem would.
*>
module magic::tests::app;
import magic;

const String[] NO_OPTIONS = support::NO_OPTIONS;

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
 Update one frame at `now`, failing the test if the frame fails.

 @param [&inout] app
*>
fn void frame_at(App* app, Millis now)
{
	fake_now = now;
	if (catch err = app.update()) test::@check(false, "the frame failed: %s", err);
}

fn void run_answers_zero_when_the_platform_stops() @test
{
	App app;

	int code = app.run(NO_OPTIONS, &support::no_gems);

	test::eq(code, 0);
}

fn void run_starts_the_program_once() @test
{
	App app;
	CountingHooks hooks;

	app.run(NO_OPTIONS, &hooks);

	test::eq(hooks.starts, (usz)1);
}

fn void run_exits_the_program_once() @test
{
	App app;
	CountingHooks hooks;

	app.run(NO_OPTIONS, &hooks);

	test::eq(hooks.exits, (usz)1);
}

fn void run_leaves_the_app_closed() @test
{
	App app;

	app.run(NO_OPTIONS, &support::no_gems);

	test::eq(app.state, app::State.UNINITIALIZED);
}

fn void close_frees_everything_open_allocated() @test
{
	support::@reset_ambient_after_test();
	Ledger ledger;
	memory::use(&ledger);
	defer memory::use(null);
	App app;
	app.open(NO_OPTIONS, &support::no_gems);

	app.close();

	test::eq(ledger.usage.total.live(), 0);
}

fn void open_leaves_the_app_running() @test
{
	support::@with_app(NO_OPTIONS; App* app)
	{
		test::eq(app.state, app::State.RUNNING);
	};
}

fn void an_exit_request_makes_the_app_exit() @test
{
	support::@with_app(NO_OPTIONS; App* app)
	{
		app.events.fire(null, { .code = APP_REQUEST_EXIT });

		test::eq(app.state, app::State.EXITING);
	};
}

fn void the_app_exits_when_the_platform_stops() @test
{
	support::@with_app(NO_OPTIONS; App* app)
	{
		(void)app.update();

		test::eq(app.state, app::State.EXITING);
	};
}

fn void update_answers_false_once_the_app_is_exiting() @test
{
	support::@with_app(NO_OPTIONS; App* app)
	{
		app.events.fire(null, { .code = APP_REQUEST_EXIT });

		bool? running = app.update();

		test::eq(running ?? true, false);
	};
}

fn void update_fails_in_the_error_state() @test
{
	support::@with_app(NO_OPTIONS; App* app)
	{
		app.state = ERROR;

		bool? running = app.update();

		test::@error(running, app::FAILED);
	};
}

fn void every_frame_updates_the_program_once() @test
{
	CountingHooks hooks;
	support::@with_app(NO_OPTIONS, &hooks; App* app)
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
	support::@with_app(NO_OPTIONS, &hooks; App* app)
	{
		use_fake_platform(app);

		frame_at(app, 1000);

		test::eq(hooks.fixed_updates, (usz)0);
	};
}

fn void a_long_frame_runs_one_fixed_update_per_fixed_step() @test
{
	CountingHooks hooks;
	support::@with_app(NO_OPTIONS, &hooks; App* app)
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
	support::@with_app(NO_OPTIONS, &hooks; App* app)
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
	support::@with_app(NO_OPTIONS, &hooks; App* app)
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
	support::@with_app(NO_OPTIONS, &hooks; App* app)
	{
		use_fake_platform(app);
		app.events.queue(null, { .code = WINDOW_OPENED });

		frame_at(app, 1000);

		test::eq(hooks.events, (usz)1);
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

fn void a_warm_reload_reads_the_command_line_again() @test
{
	CountingHooks hooks;

	support::@with_app({ "app", "--name", "Warm" }, &hooks; App* app)
	{
		app.name = "Changed";

		app.warm_reload();

		test::eq(app.name, "Warm");
	};
}

// Warm reloads: closing the app and opening it again, in place.

fn void a_warm_reload_request_marks_the_app_reloading() @test
{
	support::@with_app(NO_OPTIONS; App* app)
	{
		app.request_warm_reload("the test asked for one");

		test::eq(app.state, app::State.RELOADING);
	};
}

fn void update_answers_false_once_a_warm_reload_is_due() @test
{
	support::@with_app(NO_OPTIONS; App* app)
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
	support::@with_app(NO_OPTIONS; App* app)
	{
		app.request_warm_reload("the test asked for one");

		app.warm_reload();

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void a_warm_reload_is_counted() @test
{
	support::@with_app(NO_OPTIONS; App* app)
	{
		app.warm_reload();

		test::eq(app.warm_reloads, 1u);
	};
}

fn void a_warm_reload_exits_the_program() @test
{
	CountingHooks hooks;
	support::@with_app(NO_OPTIONS, &hooks; App* app)
	{
		app.warm_reload();

		test::eq(hooks.exits, (usz)1);
	};
}

fn void a_warm_reload_starts_the_program_again() @test
{
	CountingHooks hooks;
	support::@with_app(NO_OPTIONS, &hooks; App* app)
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
	app.open(NO_OPTIONS, &support::no_gems);
	defer app.close();
	sz after_open = ledger.usage.total.live();

	app.warm_reload();

	test::eq(ledger.usage.total.live(), after_open);
}

fn void run_carries_on_after_a_warm_reload() @test
{
	App app;
	CountingHooks hooks = { .warm_reload_on_start = true };

	app.run(NO_OPTIONS, &hooks);

	test::eq(hooks.starts, (usz)2);
}

fn void run_answers_zero_after_a_warm_reload() @test
{
	App app;
	CountingHooks hooks = { .warm_reload_on_start = true };

	int code = app.run(NO_OPTIONS, &hooks);

	test::eq(code, 0);
}
