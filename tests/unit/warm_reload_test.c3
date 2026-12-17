<* Warm reloads: closing the app and opening it again, in place. *>
module magic::tests::warm_reload;
import magic, magic::tests::support;

const String[] NO_GEMS = support::NO_GEMS;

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
