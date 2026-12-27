<* What a gem describes about itself: `gems::describe` and `gems::@implements`. *>
module magic::tests::gems;
import magic;

fn void implements_names_entries_as_apis_register_them() @test
{
	Impl[] impls = gems::@implements((TestApi){ .greet = &gem_greet });

	test::eq(impls[0].name, GREET);
}

fn void implements_points_at_the_gems_code() @test
{
	Impl[] impls = gems::@implements((TestApi){ .greet = &gem_greet });

	test::eq(impls[0].address, (void*)&gem_greet);
}

fn void implements_skips_entries_the_gem_leaves_unset() @test
{
	Impl[] impls = gems::@implements((TestApi){ .greet = &gem_greet });

	test::eq(impls.len, 1);
}

fn void describe_keeps_the_gems_requirements() @test
{
	gems::Desc desc = gems::describe(log::current(), memory::current(), "test", "1.0", "a test gem", "nobody", requires: { "a", "b" });

	test::eq(desc.dependencies.len, 2);
	test::eq(desc.dependencies[1], "b");
}

fn void describe_stamps_the_engines_abi_version() @test
{
	gems::Desc desc = gems::describe(log::current(), memory::current(), "test", "1.0", "a test gem", "nobody");

	test::eq(desc.abi_version, gems::ABI_VERSION);
}

fn void describe_asks_for_hot_reloads_by_default() @test
{
	gems::Desc desc = gems::describe(log::current(), memory::current(), "test", "1.0", "a test gem", "nobody");

	test::eq(desc.reload, ReloadKind.HOT);
}

fn void describe_keeps_a_warm_reload_request() @test
{
	gems::Desc desc = gems::describe(log::current(), memory::current(), "test", "1.0", "a test gem", "nobody", reload: WARM);

	test::eq(desc.reload, ReloadKind.WARM);
}

fn void describe_puts_the_handed_log_and_ledger_in_use() @test
{
	Log* log_before = log::current();
	Ledger* memory_before = memory::current();
	defer log::use(log_before);
	defer memory::use(memory_before);
	Log log;
	Ledger ledger;

	gems::describe(&log, &ledger, "test", "1.0", "a test gem", "nobody");

	test::eq((void*)log::current(), (void*)&log);
	test::eq((void*)memory::current(), (void*)&ledger);
}
