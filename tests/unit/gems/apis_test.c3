<* Apis: the functions gems may implement, named by reflection. *>
module magic::tests::gems;
import magic;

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

fn void init_registers_the_tables_of_the_app() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        test::eq(@ok(registry.find("magic::platform::WindowApi.poll_event")), true);
    };
}

fn void tables_of_two_modules_with_one_name_keep_apart() @test
{
    @with_apis(; gems::Apis* registry, Heard* heard)
    {
        tests::gems::Api test_api = { .init = &default_greet };

        registry.register(&test_api);

        test::eq(@ok(registry.find("magic::graphics::Api.init")), true);
        test::eq(@ok(registry.find("magic::tests::gems::Api.init")), true);
    };
}
