<* Tests of the loop over a query: it gives each entity with its components, and it always ends the query. *>
module magic::tests::ecs;
import magic;

// --- Public API ---

fn void each_gives_the_components_of_each_entity() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        float sum;

        world.@each(Placed; ecs::Entity entity, Placed it) { sum += it.position.x; };

        test::eq(sum, 4.0f);
    };
}

fn void each_gives_the_entity_of_the_components() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        ulong sum;

        world.@each(Placed; ecs::Entity entity, Placed it) { sum += (ulong)entity; };

        test::eq(sum, 15UL);
    };
}

fn void a_return_from_the_loop_ends_the_query() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        leave_early(world);

        test::eq(fake.machine.calls.count("query_end"), 1);
    };
}

fn void a_return_from_the_loop_reads_no_more_chunks() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        leave_early(world);

        test::eq((sz)fake.chunks_given, 1);
    };
}

fn void a_component_with_no_id_matches_no_entity() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        fake.machine.refuses = true;
        sz entities;

        world.@each(Placed; ecs::Entity entity, Placed it) { entities++; };

        test::eq(entities, 0);
    };
}

fn void each_gives_every_row_of_a_chunk() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        fake.has_one_chunk = true;
        float sum;
        ulong entities;

        world.@each(Placed; ecs::Entity entity, Placed it)
        {
            sum = sum * 10 + it.position.x;
            entities = entities * 10 + (ulong)entity;
        };

        test::eq(sum, 13.0f);
        test::eq(entities, 78UL);
        test::eq(fake.machine.calls.count("query_start"), 1);
    };
}

// --- Private API ---

<* @param [&inout] world *>
fn void leave_early(ecs::World* world)
{
    world.@each(Placed; ecs::Entity entity, Placed it) { return; };
}
