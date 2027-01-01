<* Apis: the functions gems may implement, named by reflection. *>
module magic::tests::gems;
import magic;

// --- Public API ---

fn void every_entry_of_a_table_is_registered() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        TestApi api = defaults();

        registry.register(&api, log);

        test::eq(@ok(registry.try_find(GREET)), true);
        test::eq(@ok(registry.try_find(COUNT)), true);
    };
}

fn void a_registered_fn_points_at_its_table_entry() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        TestApi api = defaults();

        registry.register(&api, log);

        gems::ApiFn* greet = registry.try_find(GREET) ?? null;
        test::eq(greet ? greet.address : null, (void**)&api.greet);
    };
}

fn void a_name_not_in_the_table_is_not_found() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        TestApi api = defaults();
        registry.register(&api, log);

        gems::ApiFn*? missing = registry.try_find("magic::tests::gems::TestApi.missing");

        test::@error(missing, NOT_FOUND);
    };
}

fn void a_second_table_under_taken_names_is_refused() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        TestApi api = defaults();
        TestApi other = defaults();
        registry.register(&api, log);

        registry.register(&other, log);

        gems::ApiFn* greet = registry.try_find(GREET) ?? null;
        test::eq(greet ? greet.address : null, (void**)&api.greet);
    };
}

fn void a_second_table_under_taken_names_is_warned_about() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        TestApi api = defaults();
        TestApi other = defaults();
        registry.register(&api, log);

        registry.register(&other, log);

        test::eq(heard.count("'" +++ GREET +++ "' is already registered elsewhere"), 1);
    };
}

fn void the_same_table_registered_again_is_not_warned_about() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        TestApi api = defaults();
        registry.register(&api, log);

        registry.register(&api, log);

        test::eq(heard.len(), 0);
    };
}

fn void init_registers_the_tables_of_the_app() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        test::eq(@ok(registry.try_find("magic::platform::WindowApi.pump")), true);
    };
}

fn void tables_of_two_modules_with_one_name_keep_apart() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        tests::gems::Api test_api = { .init = &default_greet };

        registry.register(&test_api, log);

        test::eq(@ok(registry.try_find("magic::graphics::Api.init")), true);
        test::eq(@ok(registry.try_find("magic::tests::gems::Api.init")), true);
    };
}

fn void each_table_of_the_app_is_registered() @test
{
    @with_apis(; gems::Apis* registry, debug::Log* log, Heard* heard)
    {
        const String[*] ENTRIES = {
            "magic::platform::WindowApi.pump",
            "magic::assets::SimplifierApi.make_levels",
            "magic::platform::InputApi.read",
            "magic::platform::ClockApi.datetime",
            "magic::platform::FileSystemApi.read_dir",
            "magic::platform::LibrariesApi.find_symbol",
            "magic::platform::ThreadsApi.try_join",
            "magic::graphics::Api.present",
            "magic::ecs::EntitiesApi.create",
        };
        foreach (name : ENTRIES) test::@check(@ok(registry.try_find(name)), "'%s' is not registered", name);
    };
}
