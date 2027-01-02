<* What a gem describes about itself: `gems::describe` and `gems::@implements`. *>
module magic::tests::gems;
import magic;

// --- Public API ---

fn void implements_names_entries_as_apis_register_them() @test
{
    gems::Entries entries = gems::@implements((TestApi){ .greet = &gem_greet });

    test::eq(entries.functions[0].name, GREET);
}

fn void implements_points_at_the_gems_code() @test
{
    gems::Entries entries = gems::@implements((TestApi){ .greet = &gem_greet });

    test::eq(entries.functions[0].address, (void*)&gem_greet);
}

fn void implements_skips_entries_the_gem_leaves_unset() @test
{
    gems::Entries entries = gems::@implements((TestApi){ .greet = &gem_greet });

    test::eq(entries.count, (usz)1);
}

fn void describe_keeps_the_gems_requirements() @test
{
    gems::Description description;

    gems::describe(&description, gems::ABI_VERSION, "test", "1.0", "a test gem", "nobody", requires: { "a", "b" });

    test::eq(description.requires().len, 2);
    test::eq(description.requires()[1], "b");
}

fn void describe_keeps_what_the_gem_implements() @test
{
    gems::Description description;

    gems::describe(
        &description,
        gems::ABI_VERSION,
        "test",
        "1.0",
        "a test gem",
        "nobody",
        implements: gems::@implements((TestApi){ .greet = &gem_greet })
    );

    test::eq(description.implements().len, 1);
}

fn void source_version_is_new_after_a_change_of_a_file() @test
{
    ulong version = gems::@source_version("one", "two");

    test::eq(gems::@source_version("one", "two"), version);
    test::ne(gems::@source_version("one!", "two"), version);
    test::ne(gems::@source_version("one", "two!"), version);
    test::ne(gems::@source_version("two", "one"), version);
}

fn void describe_keeps_the_source_version() @test
{
    gems::Description description;

    gems::describe(&description, gems::ABI_VERSION, "test", "1.0", "a test gem", "nobody", source_version: 7);

    test::eq(description.source_version, 7UL);
}

fn void state_has_the_size_of_its_type() @test
{
    gems::State state = gems::@state(HotState);

    test::eq(state.size, HotState::size);
}

fn void the_free_of_a_state_calls_the_one_of_its_type() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        HotState hot = { .log = log, .loads = 3 };
        gems::State state = gems::@state(HotState);

        state.free(&hot);

        test::eq(heard.count("hot: freed after load 3"), 1);
    };
}

fn void state_of_a_type_with_no_free_has_none() @test
{
    gems::State state = gems::@state(GrownHotState);

    test::eq((void*)state.free, null);
    test::eq(state.size, GrownHotState::size);
}

fn void describe_keeps_the_state() @test
{
    gems::Description description;

    gems::describe(
        &description,
        gems::ABI_VERSION,
        "test",
        "1.0",
        "a test gem",
        "nobody",
        state: gems::@state(HotState)
    );

    test::eq(description.state.size, HotState::size);
}

fn void describe_keeps_a_warm_reload_request() @test
{
    gems::Description description;

    gems::describe(&description, gems::ABI_VERSION, "test", "1.0", "a test gem", "nobody", reload: WARM);

    test::eq(description.reload, gems::ReloadKind.WARM);
}

fn void describe_answers_the_gems_abi_version() @test
{
    gems::Description description;

    uint abi = gems::describe(&description, gems::ABI_VERSION, "test", "1.0", "a test gem", "nobody");

    test::eq(abi, gems::ABI_VERSION);
}

fn void describe_fills_nothing_in_for_a_host_of_another_abi() @test
{
    gems::Description description;

    gems::describe(&description, gems::ABI_VERSION + 1, "test", "1.0", "a test gem", "nobody");

    test::eq(description.name, "");
}
