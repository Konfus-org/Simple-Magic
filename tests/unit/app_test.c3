module magic::tests::app;
import magic;

usz started;
usz exited;

fn void on_start() => started++;
fn void on_exit() => exited++;

fn void an_app_with_no_platform_runs_and_closes_cleanly() @test
{
	started = exited = 0;
	// No gems and no platform gem: the default pump answers false, so the
	// first frame ends the run. close() checks the memory books balance.
	int code = app::run({ "app", "--dirs", ".", "", "Assets" }, { .on_start = &on_start, .on_exit = &on_exit });
	test::eq(code, 0);
	test::eq(started, (usz)1);
	test::eq(exited, (usz)1);
	test::eq(app::instance().state, AppState.UNINITIALIZED);
	test::eq(memory::usage().total.live(), 0);
}

fn void the_command_line_configures_the_app() @test
{
	App* a = app::open({ "app", "--name", "Tested", "--window", "800", "600", "1", "--dirs", "root", "", "assets" });
	defer app::close(a);
	test::eq(a.name, "Tested");
	test::eq(a.platform.window.size.width, 800u);
	test::eq(a.platform.window.size.height, 600u);
	test::eq(a.platform.window.mode, (char)1);
	test::eq(a.dirs.root, "root");
	test::eq(a.dirs.asset_folder, "assets");
}

fn void a_requested_exit_ends_the_loop() @test
{
	App* a = app::open({ "app", "--dirs", ".", "", "Assets" });
	defer app::close(a);
	a.state = RUNNING;
	events::fire(null, { .code = APP_REQUEST_EXIT });
	test::eq(a.state, AppState.EXITING);
	bool? running = app::pump(a);
	if (catch err = running)
	{
		test::@check(false, "the frame failed: %s", err);
		return;
	}
	test::eq(running, false);
}

fn void the_error_state_is_a_fault() @test
{
	App* a = app::open({ "app", "--dirs", ".", "", "Assets" });
	defer app::close(a);
	a.state = ERROR;
	test::@error(app::pump(a), app::APP_FAILED);
}

fn void the_fixed_step_is_sixty_hertz_in_milliseconds() @test
{
	test::eq_approx(chrono::FIXED_DT, 16.6666667, places: 5);
}
