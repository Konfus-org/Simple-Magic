<*
 The file watcher: deciding when a gem's file has changed and settled.

 The file is a stamp the test sets, read through the platform Api, and the
 gem is one that asks for a warm reload, so a reload shows as the app's state
 and no library is ever opened.
*>
module magic::tests::gems;
import magic;

const Millis SETTLE = 250;

long stamp;

fn long stamp_now(String path) => stamp;
fn long stamp_from_another_clock(String path) => stamp + 1_000_000;

<*
 Run the body with a running app whose loader holds one gem, `gem`, and whose
 watcher has already taken stamp 100 as the file the gem was loaded from.
*>
macro @with_watched_gem(; @body(App* app, Gem* gem))
{
	App app = { .state = RUNNING, .platform.api.modified_time = &stamp_now };
	app.gems.init(&app);
	defer app.gems.loaded.free();
	app.gems.watcher = { .enabled = true, .poll_interval = 0, .settle_time = SETTLE };
	Gem gem = { .owner = &app, .path = "watched.so", .desc = { .name = "watched", .reload = WARM } };
	app.gems.loaded.push(&gem);
	stamp = 100;
	app.gems.update(0);
	@body(&app, &gem);
}

fn void the_watcher_leaves_an_unchanged_gem_alone() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		app.gems.update(1000);

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void the_watcher_reloads_a_changed_gem_once_it_settles() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		stamp = 200;
		app.gems.update(1000);

		app.gems.update(1000 + SETTLE);

		test::eq(app.state, app::State.RELOADING);
	};
}

fn void the_watcher_waits_for_a_change_to_settle() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		stamp = 200;
		app.gems.update(1000);

		app.gems.update(1000 + SETTLE - 1);

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void the_watcher_waits_while_a_file_keeps_changing() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		stamp = 200;
		app.gems.update(1000);
		stamp = 300;

		app.gems.update(1000 + SETTLE);

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void the_watcher_waits_out_a_file_gone_mid_build() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		stamp = 0;
		app.gems.update(1000);

		app.gems.update(1000 + SETTLE);

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void a_file_back_as_it_was_is_not_a_change() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		stamp = 200;
		app.gems.update(1000);
		stamp = 100;

		app.gems.update(1000 + SETTLE);

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void the_watcher_polls_no_sooner_than_its_interval() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		app.gems.watcher.poll_interval = 5000;
		app.gems.update(1000);
		stamp = 200;
		app.gems.update(2000);

		app.gems.update(2000 + SETTLE);

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void a_disabled_watcher_reloads_nothing() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		app.gems.watcher.enabled = false;
		stamp = 200;
		app.gems.update(1000);

		app.gems.update(1000 + SETTLE);

		test::eq(app.state, app::State.RUNNING);
	};
}

fn void a_new_platform_clock_is_not_a_change() @test
{
	@with_watched_gem(; App* app, Gem* gem)
	{
		app.platform.api.modified_time = &stamp_from_another_clock;
		app.gems.update(1000);

		app.gems.update(1000 + SETTLE);

		test::eq(app.state, app::State.RUNNING);
	};
}
