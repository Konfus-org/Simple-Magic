<*
 How a gem is reloaded, and finding a loaded gem by name. The gems here are
 descriptions only: none of these paths opens a library.
*>
module magic::tests::gems;
import magic;

<* Run the body with a running app whose loader holds `first` and `second`, in that order. *>
macro @with_two_gems(Desc first_desc, Desc second_desc; @body(App* app, Gem* first, Gem* second))
{
	App app = { .state = RUNNING };
	app.gems.init(&app);
	defer app.gems.loaded.free();
	Gem first = { .owner = &app, .path = "first.so", .desc = first_desc };
	Gem second = { .owner = &app, .path = "second.so", .desc = second_desc };
	app.gems.loaded.push(&first);
	app.gems.loaded.push(&second);
	@body(&app, &first, &second);
}

fn void a_gem_that_cannot_hot_reload_answers_warm() @test
{
	@with_two_gems({ .name = "first", .reload = WARM }, { .name = "second" }; App* app, Gem* first, Gem* second)
	{
		ReloadKind kind = first.reload();

		test::eq(kind, ReloadKind.WARM);
	};
}

fn void a_gem_that_cannot_hot_reload_asks_the_app_for_a_warm_reload() @test
{
	@with_two_gems({ .name = "first", .reload = WARM }, { .name = "second" }; App* app, Gem* first, Gem* second)
	{
		first.reload();

		test::eq(app.state, app::State.RELOADING);
	};
}

fn void a_gem_another_requires_asks_the_app_for_a_warm_reload() @test
{
	String[] needs_first = { "first" };

	@with_two_gems({ .name = "first" }, { .name = "second", .dependencies = needs_first }; App* app, Gem* first, Gem* second)
	{
		first.reload();

		test::eq(app.state, app::State.RELOADING);
	};
}

fn void a_reload_while_a_warm_reload_is_due_answers_warm() @test
{
	@with_two_gems({ .name = "first" }, { .name = "second" }; App* app, Gem* first, Gem* second)
	{
		app.state = RELOADING;

		ReloadKind kind = first.reload();

		test::eq(kind, ReloadKind.WARM);
	};
}

fn void a_loaded_gem_is_found_by_its_name() @test
{
	@with_two_gems({ .name = "first" }, { .name = "second" }; App* app, Gem* first, Gem* second)
	{
		Gem* found = app.gems.find("second");

		test::eq(found, second);
	};
}

fn void a_gem_that_is_not_loaded_is_not_found() @test
{
	@with_two_gems({ .name = "first" }, { .name = "second" }; App* app, Gem* first, Gem* second)
	{
		Gem* found = app.gems.find("third");

		test::eq(found, null);
	};
}
