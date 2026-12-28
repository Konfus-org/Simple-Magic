<* What a gem describes about itself: `gems::describe` and `gems::@implements`. *>
module magic::tests::gems;
import magic;

fn void implements_names_entries_as_apis_register_them() @test
{
    gems::Entries entries = gems::@implements((TestApi){ .greet = &gem_greet });

    test::eq(entries.fns[0].name, GREET);
}

fn void implements_points_at_the_gems_code() @test
{
    gems::Entries entries = gems::@implements((TestApi){ .greet = &gem_greet });

    test::eq(entries.fns[0].address, (void*)&gem_greet);
}

fn void implements_skips_entries_the_gem_leaves_unset() @test
{
    gems::Entries entries = gems::@implements((TestApi){ .greet = &gem_greet });

    test::eq(entries.count, (usz)1);
}

fn void describe_keeps_the_gems_requirements() @test
{
    gems::Desc desc;

    gems::describe(&desc, gems::ABI_VERSION, "test", "1.0", "a test gem", "nobody", requires: { "a", "b" });

    test::eq(desc.requires().len, 2);
    test::eq(desc.requires()[1], "b");
}

fn void describe_keeps_what_the_gem_implements() @test
{
    gems::Desc desc;

    gems::describe(
        &desc,
        gems::ABI_VERSION,
        "test",
        "1.0",
        "a test gem",
        "nobody",
        implements: gems::@implements((TestApi){ .greet = &gem_greet })
    );

    test::eq(desc.implements().len, 1);
}

fn void describe_keeps_a_warm_reload_request() @test
{
    gems::Desc desc;

    gems::describe(&desc, gems::ABI_VERSION, "test", "1.0", "a test gem", "nobody", reload: WARM);

    test::eq(desc.reload, gems::ReloadKind.WARM);
}

fn void describe_answers_the_gems_abi_version() @test
{
    gems::Desc desc;

    uint abi = gems::describe(&desc, gems::ABI_VERSION, "test", "1.0", "a test gem", "nobody");

    test::eq(abi, gems::ABI_VERSION);
}

fn void describe_fills_nothing_in_for_a_host_of_another_abi() @test
{
    gems::Desc desc;

    gems::describe(&desc, gems::ABI_VERSION + 1, "test", "1.0", "a test gem", "nobody");

    test::eq(desc.name, "");
}
