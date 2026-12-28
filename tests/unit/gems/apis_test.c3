<* Apis: the functions gems may implement, named by reflection. *>
module magic::tests::gems;
import magic;

const FakeLibrary[] A_GEM = { { .file = "gem.so", .code = &gem_greet } };

fn void every_entry_of_a_table_is_registered() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        TestApi api = defaults();

        registry.register(&api);

        test::eq(@ok(registry.find(GREET)), true);
        test::eq(@ok(registry.find(COUNT)), true);
    };
}

fn void a_registered_fn_points_at_its_table_entry() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        TestApi api = defaults();

        registry.register(&api);

        gems::ApiFn* greet = registry.find(GREET) ?? null;
        test::eq(greet ? greet.address : null, (void**)&api.greet);
    };
}

fn void a_name_not_in_the_table_is_not_found() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        TestApi api = defaults();
        registry.register(&api);

        gems::ApiFn*? missing = registry.find("magic::tests::gems::TestApi.missing");

        test::@error(missing, NOT_FOUND);
    };
}

fn void a_second_table_under_taken_names_is_refused() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        TestApi api = defaults();
        TestApi other = defaults();
        registry.register(&api);

        registry.register(&other);

        gems::ApiFn* greet = registry.find(GREET) ?? null;
        test::eq(greet ? greet.address : null, (void**)&api.greet);
    };
}

fn void a_second_table_under_taken_names_is_warned_about() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        TestApi api = defaults();
        TestApi other = defaults();
        registry.register(&api);

        registry.register(&other);

        test::eq(heard.count("'" +++ GREET +++ "' is already registered elsewhere"), 1);
    };
}

fn void the_same_table_registered_again_is_not_warned_about() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        TestApi api = defaults();
        registry.register(&api);

        registry.register(&api);

        test::eq(heard.len(), 0);
    };
}

fn void resetting_its_library_puts_a_fn_back_to_its_default() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        support::@with_machine(A_GEM; Machine* machine)
        {
            platform::Libraries libraries = { .api = support::LIBRARIES, .backend = machine };
            TestApi api = defaults();
            registry.register(&api);
            api.greet = &gem_greet; // As a gem would implement it.

            registry.reset_in_library(&libraries, machine.library("gem.so"));

            test::eq(api.greet(), 1);
        };
    };
}

fn void resetting_a_library_answers_how_many_fns_it_reset() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        support::@with_machine(A_GEM; Machine* machine)
        {
            platform::Libraries libraries = { .api = support::LIBRARIES, .backend = machine };
            TestApi api = defaults();
            registry.register(&api);
            api.greet = &gem_greet;

            sz reset = registry.reset_in_library(&libraries, machine.library("gem.so"));

            test::eq(reset, 1);
        };
    };
}

fn void resetting_another_library_leaves_a_fn_implemented() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        support::@with_machine({ { .file = "gem.so", .code = &gem_greet }, { .file = "other.so" } }; Machine* machine)
        {
            platform::Libraries libraries = { .api = support::LIBRARIES, .backend = machine };
            TestApi api = defaults();
            registry.register(&api);
            api.greet = &gem_greet;

            registry.reset_in_library(&libraries, machine.library("other.so"));

            test::eq(api.greet(), 2);
        };
    };
}

fn void the_window_table_registers_a_fn_per_entry() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        platform::WindowApi api = platform::WINDOW_DEFAULTS;

        registry.register(&api);

        test::eq(@ok(registry.find("magic::platform::WindowApi.poll_event")), true);
    };
}

fn void tables_of_two_modules_with_one_name_keep_apart() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        tests::gems::Api test_api = { .init = &default_greet };
        graphics::Api graphics_api = graphics::DEFAULTS;
        registry.register(&test_api);

        registry.register(&graphics_api);

        test::eq(@ok(registry.find("magic::graphics::Api.init")), true);
        test::eq(@ok(registry.find("magic::tests::gems::Api.init")), true);
    };
}
