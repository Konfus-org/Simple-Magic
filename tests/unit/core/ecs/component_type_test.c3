<* Tests of the component types that a file can name. *>
module magic::tests::ecs::domains;
import magic, magic::tests::ecs::domains::other;

// --- Types ---

struct Crate <Item>
{
    Item item;
}

struct Chest <Item>
{
    Item item;
}

alias MarkCrate = Crate{Mark};

alias MarkChest = Chest{Mark};

// --- Public API ---

fn void unregister_removes_the_component_type_with_the_same_defaults() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [{ "Mark": { "number": 1 } }] }`;
        Mark first = { .extra = 1 };
        Mark second = { .extra = 2 };
        world.register_component(ecs::component_type{Mark}(&first));
        world.register_component(ecs::component_type{Mark}(&second));

        world.unregister_component(ecs::component_type{Mark}(&first));

        test::eq(@ok(world.try_load(FIRST)), true);
        test::eq(world.get(marked(world, 1), Mark).extra, 2);
    };
}

fn void a_component_type_with_the_name_of_another_is_refused() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(world.register_component(ecs::component_type{Mark}()), true);
        test::eq(world.register_component(ecs::component_type{other::Mark}()), false);
    };
}

fn void two_generic_component_types_with_one_parameter_each_keep_their_name() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(world.register_component(ecs::component_type{MarkCrate}()), true);
        test::eq(world.register_component(ecs::component_type{MarkChest}()), true);

        test::eq(world.component_types.find("Crate{Mark}").type, type_id(MarkCrate));
        test::eq(world.component_types.find("Chest{Mark}").type, type_id(MarkChest));
    };
}

fn void a_refused_component_type_is_an_error_with_its_name() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        world.register_component(ecs::component_type{Mark}());

        world.register_component(ecs::component_type{other::Mark}());

        test::eq(machine.heard.count("The component 'Mark' is not registered: a different type has its name."), 1);
    };
}

fn void a_component_type_with_the_type_id_of_another_is_refused() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::ComponentType fake = ecs::component_type{Extra}();
        fake.type = type_id(Mark);
        world.register_component(ecs::component_type{Mark}());

        test::eq(world.register_component(fake), false);

        test::eq(machine.heard.count("The component 'Extra' is not registered: a different type has its type id."), 1);
    };
}

fn void an_entity_that_does_not_read_is_an_error_that_names_the_part() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        world.register_component(ecs::component_type{Mark}());
        machine.files[0].text = `{ "entities": [
            5, { "Mark": { "number": "x" } }, { "tags": 5 }, { "None": {} }, { "Mark": { "number": 9 } }] }`;

        test::eq(@ok(world.try_load(FIRST)), true);

        test::eq(machine.heard.count("an entity is not JSON"), 1);
        test::eq(machine.heard.count("the 'Mark' of an entity did not read"), 1);
        test::eq(machine.heard.count("the 'tags' of an entity did not read"), 1);
        test::eq(machine.heard.count("the component 'None', which nothing registered"), 1);
        test::ne((ulong)marked(world, 9), 0UL); // The others do not stop it.
    };
}

fn void unregister_keeps_the_other_component_types() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        world.register_component(ecs::component_type{Mark}());
        world.register_component(ecs::component_type{Extra}());

        world.unregister_component(ecs::component_type{Mark}());

        machine.files[0].text = `{ "entities": [{ "Extra": {} }] }`;
        test::eq(@ok(world.try_load(FIRST)), true);
        test::eq(machine.heard.count("which nothing registered"), 0);
    };
}

struct Extra
{
    int size;
}

<* A type that has the name of a component in a different module. *>
module magic::tests::ecs::domains::other;

struct Mark
{
    int size;
}
