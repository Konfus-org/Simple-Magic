<* Apis: the functions gems may implement, named by reflection. *>
module magic::tests::gems;
import magic;

fn void every_entry_of_a_table_is_registered() @test
{
	@with_apis(; Apis* registry)
	{
		TestApi api = defaults();

		registry.register(&api);

		test::eq(@ok(registry.find(GREET)), true);
		test::eq(@ok(registry.find(COUNT)), true);
	};
}

fn void a_registered_fn_points_at_its_table_entry() @test
{
	@with_apis(; Apis* registry)
	{
		TestApi api = defaults();

		registry.register(&api);

		ApiFn* greet = registry.find(GREET) ?? null;
		test::eq(greet ? greet.address : null, (void**)&api.greet);
	};
}

fn void a_name_not_in_the_table_is_not_found() @test
{
	@with_apis(; Apis* registry)
	{
		TestApi api = defaults();
		registry.register(&api);

		ApiFn*? missing = registry.find("magic::tests::gems::TestApi.missing");

		test::@error(missing, NOT_FOUND);
	};
}

fn void a_second_table_under_taken_names_is_refused() @test
{
	@with_apis(; Apis* registry)
	{
		TestApi api = defaults();
		TestApi other = defaults();
		registry.register(&api);

		registry.register(&other);

		ApiFn* greet = registry.find(GREET) ?? null;
		test::eq(greet ? greet.address : null, (void**)&api.greet);
	};
}

fn void resetting_its_library_puts_a_fn_back_to_its_default() @test
{
	@with_apis(; Apis* registry)
	{
		TestApi api = defaults();
		registry.register(&api);
		api.greet = &gem_greet; // As a gem would implement it.

		registry.reset_in_library(support::this_library());

		test::eq(api.greet(), 1);
	};
}

fn void resetting_another_library_leaves_a_fn_implemented() @test
{
	@with_apis(; Apis* registry)
	{
		TestApi api = defaults();
		registry.register(&api);
		api.greet = &gem_greet;

		registry.reset_in_library(support::another_library());

		test::eq(api.greet(), 2);
	};
}

fn void the_platform_table_registers_a_fn_per_entry() @test
{
	@with_apis(; Apis* registry)
	{
		platform::Api api = platform::DEFAULTS;

		registry.register(&api);

		test::eq(@ok(registry.find("magic::platform::Api.poll_event")), true);
	};
}

fn void tables_of_two_modules_with_one_name_keep_apart() @test
{
	@with_apis(; Apis* registry)
	{
		platform::Api platform_api = platform::DEFAULTS;
		graphics::Api graphics_api = graphics::DEFAULTS;
		registry.register(&platform_api);

		registry.register(&graphics_api);

		test::eq(@ok(registry.find("magic::graphics::Api.init")), true);
	};
}
