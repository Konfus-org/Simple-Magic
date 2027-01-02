<* Tests of the world: each method calls its entry of the `Api` with the id of the component type. *>
module magic::tests::ecs;
import magic, magic::tests::ecs::holder, magic::tests::ecs::other;

// --- Public API ---

fn void init_registers_the_components_of_the_engine() @test
{
    debug::Log log;
    defer log.free();
    assets::Registry assets;
    ecs::World world;
    world.init(mem, &assets, &log);
    defer world.free();

    test::eq(world.component_types.items.len(), 4);
    test::eq(world.component_types.items[0].type, type_id(components::Transform));
    test::eq(world.component_types.items[1].type, type_id(components::Renderer));
    test::eq(world.component_types.items[2].type, type_id(components::Camera));
    test::eq(world.component_types.items[3].type, type_id(components::Light));
}

fn void create_gives_the_entity_of_the_table() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        ecs::Entity entity = world.create();

        test::eq((ulong)entity, 7UL);
    };
}

fn void delete_asks_the_table() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        world.delete(7);

        test::eq(fake.machine.calls.at(0), "delete 7");
    };
}

fn void is_alive_answers_what_the_table_answers() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        fake.machine.refuses = true;

        bool alive = world.is_alive(7);

        test::eq(alive, false);
    };
}

fn void component_registers_the_name_and_the_layout_of_the_type() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        world.component_id(Position);

        test::eq(fake.machine.calls.at(0), "register magic.tests.ecs.Position 8 4");
    };
}

fn void component_gives_two_generic_types_different_names() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        world.component_id(Holder{Position});
        world.component_id(Holder{other::Position});

        test::ne(fake.machine.calls.at(0), fake.machine.calls.at(1));
    };
}

fn void add_uses_the_id_of_the_component_type() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        world.add(7, Position);

        test::eq(fake.machine.calls.at(1), "add 7 3");
    };
}

fn void set_writes_the_value_into_the_component() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        test::eq(world.set(7, (Position){ 5, 6 }), true);

        test::eq(fake.positions[0].x, 5.0f);
        test::eq(fake.positions[0].y, 6.0f);
    };
}

fn void set_of_a_dead_entity_is_refused() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        fake.machine.refuses = true;

        bool was_set = world.set(7, (Position){ 5, 6 });

        test::eq(was_set, false);
    };
}

fn void get_gives_the_component_of_the_table() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        Position* position = world.get(7, Position);

        test::eq(position.y, 2.0f);
    };
}

fn void remove_uses_the_id_of_the_component_type() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        world.remove(7, Position);

        test::eq(fake.machine.calls.at(1), "remove 7 3");
    };
}

fn void the_world_of_an_app_with_no_gem_makes_no_entity() @test
{
    support::@with_app(; app::Application* app, Machine* machine)
    {
        ecs::Entity entity = app.world.create();

        test::eq((ulong)entity, (ulong)ecs::NO_ENTITY);
    };
}

fn void a_tag_is_a_component_with_no_data() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        world.add_tag(7, "enemy");

        test::eq(fake.machine.calls.at(0), "register tag enemy 0 0");
        test::eq(fake.machine.calls.at(1), "add 7 3");
    };
}

fn void has_tag_and_remove_tag_ask_the_table() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        test::eq(world.has_tag(7, "enemy"), true);
        world.remove_tag(7, "enemy");

        test::eq(fake.machine.calls.at(1), "has 7 3");
        test::eq(fake.machine.calls.at(3), "remove 7 3");
    };
}

fn void each_tagged_gives_each_entity_with_the_tag() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        ulong sum;

        world.@each_tagged("enemy"; ecs::Entity entity) { sum += (ulong)entity; };

        test::eq(sum, 15UL);
        test::eq(fake.machine.calls.count("query_start"), 1);
        test::eq(fake.machine.calls.count("query_end"), 1);
    };
}
