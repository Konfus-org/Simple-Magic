<* What a gem describes about itself: `gems::describe` and `gems::@fills`. *>
module magic::tests::gems;
import magic;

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

fn void describe_asks_for_hot_reloads_by_default() @test
{
	gems::Desc desc = gems::describe("test", "1.0", "a test gem", "nobody");

	test::eq(desc.reload, ReloadKind.HOT);
}

fn void describe_keeps_a_warm_reload_request() @test
{
	gems::Desc desc = gems::describe("test", "1.0", "a test gem", "nobody", reload: WARM);

	test::eq(desc.reload, ReloadKind.WARM);
}
