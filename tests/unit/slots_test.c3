module magic::tests::slots;
import std::collections::list, magic;

alias GreetFn = fn int();
alias CountFn = fn int(int);

struct TestApi
{
	GreetFn greet;
	CountFn count;
}

fn int default_greet() => 1;
fn int default_count(int x) => x;
fn int gem_greet() => 2;

macro @with_slots(; @body)
{
	SlotRegistry registry;
	gems::use_slots(&registry);
	defer gems::use_slots(null);
	defer gems::clear_slots();
	Log quiet;
	log::use(&quiet);
	defer log::use(null);
	@body();
}

fn void every_entry_becomes_a_slot_named_by_reflection() @test
{
	@with_slots()
	{
		TestApi api = { &default_greet, &default_count };
		gems::register_api(&api);
		test::eq(gems::slots().slots.len(), 2);

		Slot*? greet = gems::find_slot("TestApi.greet");
		if (catch greet)
		{
			test::@check(false, "TestApi.greet was not registered");
			return;
		}
		test::eq(greet.address, (void**)&api.greet);
		test::eq(greet.fallback, (void*)&default_greet);
		test::eq(@ok(gems::find_slot("TestApi.count")), true);
		test::eq(@ok(gems::find_slot("TestApi.missing")), false);
	};
}

fn void registering_the_same_table_twice_is_a_no_op() @test
{
	@with_slots()
	{
		TestApi api = { &default_greet, &default_count };
		gems::register_api(&api);
		gems::register_api(&api);
		test::eq(gems::slots().slots.len(), 2);

		TestApi other;
		gems::register_api(&other); // Same names, different table: dropped.
		test::eq(gems::slots().slots.len(), 2);
		Slot*? greet = gems::find_slot("TestApi.greet");
		if (catch greet)
		{
			test::@check(false, "TestApi.greet is no longer registered");
			return;
		}
		test::eq(greet.address, (void**)&api.greet);
	};
}

fn void fills_lists_only_what_a_gem_sets() @test
{
	Symbol[] symbols = gems::@fills((TestApi){ .greet = &gem_greet });
	test::eq(symbols.len, 1);
	test::eq(symbols[0].name, "TestApi.greet");
	test::eq(symbols[0].address, (void*)&gem_greet);
}

fn void the_engine_tables_register_by_reflection() @test
{
	@with_slots()
	{
		PlatformApi platform = platform::DEFAULTS;
		RenderApi render = render::DEFAULTS;
		gems::register_api(&platform);
		gems::register_api(&render);
		test::eq(gems::slots().slots.len(), PlatformApi::members.len + RenderApi::members.len);
		test::eq(@ok(gems::find_slot("PlatformApi.poll_event")), true);
		test::eq(@ok(gems::find_slot("RenderApi.begin_frame")), true);
	};
}

fn void describe_keeps_its_dependencies() @test
{
	GemDesc desc = gems::describe("test", "1.0", "a test gem", "nobody", requires: { "a", "b" });
	test::eq(desc.abi_version, gems::ABI_VERSION);
	test::eq(desc.dependencies.len, 2);
	test::eq(desc.dependencies[1], "b");
	test::eq(desc.bind_host != null, true);
}

fn void a_missing_gem_fails_cleanly() @test
{
	Log quiet;
	log::use(&quiet);
	defer log::use(null);
	App owner;
	test::eq(@ok(gems::load("/nonexistent/gem.so", &owner)), false);
}
