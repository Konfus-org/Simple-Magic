<* Tests of the component types that a file can name. *>
module magic::tests::ecs::domains;
import magic, magic::tests::ecs::domains::other;

// --- Public API ---

fn void unregister_removes_the_component_type_with_the_same_defaults() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [{ "Mark": { "number": 1 } }] }`;
        Mark first = { .extra = 1 };
        Mark second = { .extra = 2 };
        world.register(ecs::component_type{Mark}(&first));
        world.register(ecs::component_type{Mark}(&second));

        world.unregister(ecs::component_type{Mark}(&first));

        test::eq(@ok(world.try_load(FIRST)), true);
        test::eq(world.get(marked(world, 1), Mark).extra, 2);
    };
}

fn void a_component_type_with_the_name_of_another_is_refused() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(world.register(ecs::component_type{Mark}()), true);
        test::eq(world.register(ecs::component_type{other::Mark}()), false);
    };
}

<* A type that has the name of a component in a different module. *>
module magic::tests::ecs::domains::other;

struct Mark
{
    int size;
}
