<* Tests of the query: it gives each chunk of the world, and it closes its cursor. *>
module magic::tests::ecs;
import magic;

fn void next_gives_each_chunk_of_the_world() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        ecs::Query query = world.query({ world.component(Position) });
        defer query.close();
        float sum;

        while (query.next()) foreach (position : query.column(0, Position)) sum += position.x;

        test::eq(sum, 4.0f);
    };
}

fn void close_gives_the_cursor_back() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        ecs::Query query = world.query({ world.component(Position) });

        query.close();

        test::eq(fake.machine.calls.count("close_query"), 1);
    };
}

fn void a_query_with_no_cursor_gives_no_chunk() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        ecs::ComponentId component = world.component(Position);
        fake.machine.refuses = true;
        ecs::Query query = world.query({ component });

        bool has_chunk = query.next();

        test::eq(has_chunk, false);
    };
}

fn void close_of_a_query_with_no_cursor_does_not_ask_the_table() @test
{
    @with_world(; ecs::World* world, FakeWorld* fake)
    {
        ecs::ComponentId component = world.component(Position);
        fake.machine.refuses = true;
        ecs::Query query = world.query({ component });

        query.close();

        test::eq(fake.machine.calls.count("close_query"), 0);
    };
}
