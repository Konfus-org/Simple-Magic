<*
 Slots: the function pointers gems fill, named by reflection, and what gems
 describe about themselves.
*>
module magic::tests::slots;
import magic, magic::tests::support;

alias GreetFn = fn int();
alias CountFn = fn int(int);

struct TestApi
{
	GreetFn greet;
	CountFn count;
}

const String GREET = "magic::tests::slots::TestApi.greet";
const String COUNT = "magic::tests::slots::TestApi.count";

fn int default_greet() => 1;
fn int default_count(int x) => x;
fn int gem_greet() => 2;

fn TestApi defaults() => { &default_greet, &default_count };

macro @with_slots(; @body(SlotRegistry* registry))
{
	SlotRegistry registry;
	registry.init();
	defer registry.free();
	@body(&registry);
}

fn void every_entry_of_a_table_becomes_a_slot() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		TestApi api = defaults();

		registry.register_api(&api);

		test::eq(@ok(registry.find(GREET)), true);
		test::eq(@ok(registry.find(COUNT)), true);
	};
}

fn void a_slot_points_at_its_table_entry() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		TestApi api = defaults();

		registry.register_api(&api);

		Slot* greet = registry.find(GREET) ?? null;
		test::eq(greet ? greet.address : null, (void**)&api.greet);
	};
}

fn void a_name_not_in_the_table_is_not_found() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		TestApi api = defaults();
		registry.register_api(&api);

		Slot*? missing = registry.find("magic::tests::slots::TestApi.missing");

		test::@error(missing, NOT_FOUND);
	};
}

fn void a_second_table_under_taken_names_is_refused() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		TestApi api = defaults();
		TestApi other = defaults();
		registry.register_api(&api);

		registry.register_api(&other);

		Slot* greet = registry.find(GREET) ?? null;
		test::eq(greet ? greet.address : null, (void**)&api.greet);
	};
}

fn void resetting_its_image_puts_a_slot_back_to_its_default() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		TestApi api = defaults();
		registry.register_api(&api);
		api.greet = &gem_greet; // As a gem would fill it.

		registry.reset_in_image(support::this_image());

		test::eq(api.greet(), 1);
	};
}

fn void resetting_another_image_leaves_a_slot_filled() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		TestApi api = defaults();
		registry.register_api(&api);
		api.greet = &gem_greet;

		registry.reset_in_image(support::another_image());

		test::eq(api.greet(), 2);
	};
}

fn void the_platform_table_registers_a_slot_per_entry() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		platform::Api api = platform::DEFAULTS;

		registry.register_api(&api);

		test::eq(@ok(registry.find("magic::platform::Api.poll_event")), true);
	};
}

fn void tables_of_two_modules_with_one_name_keep_apart() @test
{
	@with_slots(; SlotRegistry* registry)
	{
		platform::Api platform_api = platform::DEFAULTS;
		render::Api render_api = render::DEFAULTS;
		registry.register_api(&platform_api);

		registry.register_api(&render_api);

		test::eq(@ok(registry.find("magic::render::Api.init")), true);
	};
}

fn void fills_names_entries_as_slots_are_named() @test
{
	Symbol[] symbols = gems::@fills((TestApi){ .greet = &gem_greet });

	test::eq(symbols[0].name, GREET);
}

fn void fills_points_at_the_gems_code() @test
{
	Symbol[] symbols = gems::@fills((TestApi){ .greet = &gem_greet });

	test::eq(symbols[0].address, (void*)&gem_greet);
}

fn void fills_skips_entries_the_gem_leaves_unset() @test
{
	Symbol[] symbols = gems::@fills((TestApi){ .greet = &gem_greet });

	test::eq(symbols.len, 1);
}

fn void describe_keeps_the_gems_requirements() @test
{
	gems::Desc desc = gems::describe("test", "1.0", "a test gem", "nobody", requires: { "a", "b" });

	test::eq(desc.dependencies.len, 2);
	test::eq(desc.dependencies[1], "b");
}

fn void describe_stamps_the_engines_abi_version() @test
{
	gems::Desc desc = gems::describe("test", "1.0", "a test gem", "nobody");

	test::eq(desc.abi_version, gems::ABI_VERSION);
}

fn void a_gem_hot_reloads_unless_it_says_otherwise() @test
{
	gems::Desc desc = gems::describe("test", "1.0", "a test gem", "nobody");

	test::eq(desc.reload, ReloadKind.HOT);
}

fn void a_gem_can_ask_for_warm_reloads() @test
{
	gems::Desc desc = gems::describe("test", "1.0", "a test gem", "nobody", reload: WARM);

	test::eq(desc.reload, ReloadKind.WARM);
}
