<* The world that the ecs tests share: it keeps what it was asked to do, and answers with fixed data. *>
module magic::tests::ecs;
import magic;

// --- Constants and faults ---

const ecs::EntitiesApi WORLD = {
    .create = fn(w) => calls_of(w).did("create") ? 7 : ecs::NO_ENTITY,
    .delete = fn(w, entity) => (void)calls_of(w).did("delete %d", (ulong)entity),
    .is_alive = fn(w, entity) => calls_of(w).did("is_alive %d", (ulong)entity),
    .register_component = fn(w, name, size, alignment) =>
        calls_of(w).did("register %s %d %d", name, size, alignment) ? 3 : 0,
    .add = fn(w, entity, component) => position_of(w, "add", entity, component),
    .get = fn(w, entity, component) => position_of(w, "get", entity, component),
    .has = fn(w, entity, component) => calls_of(w).did("has %d %d", (ulong)entity, (ulong)component),
    .remove = fn(w, entity, component) => (void)calls_of(w).did("remove %d %d", (ulong)entity, (ulong)component),
    .query_start = fn(w, query) => (void)calls_of(w).did("query_start"),
    .query_next = &query_next,
    .query_end = fn(w, query) => (void)calls_of(w).did("query_end"),
};

// --- Types ---

struct Position
{
    float x;
    float y;
}

<* What a test asks of the world. *>
struct Placed
{
    Position* position; // Not owned.
}

<* The data of the fake: a world with two chunks of one entity. *>
struct FakeWorld
{
    Machine* machine; // Not owned.
    Position[2] positions;
    ecs::Entity[2] entities;
    usz chunks_given;
    bool has_one_chunk; // If set, one chunk has the two entities.
}

// --- Public API ---

<* Runs the body with a world that `fake` answers for. *>
macro @with_world(; @body(ecs::World* world, FakeWorld* fake))
{
    support::@with_machine(; Machine* machine)
    {
        FakeWorld fake = { .machine = machine, .positions = { { 1, 2 }, { 3, 4 } }, .entities = { 7, 8 } };
        ecs::World world = { .entities = WORLD, .backend = &fake };
        @body(&world, &fake);
    };
}

// --- Private API ---

<* @param [&in] world *>
fn Machine* calls_of(ecs::World* world) => ((FakeWorld*)world.backend).machine;

<* @param [&inout] world *>
fn void* position_of(ecs::World* world, String verb, ecs::Entity entity, ecs::ComponentId component)
{
    FakeWorld* fake = world.backend;
    if (!fake.machine.did("%s %d %d", verb, (ulong)entity, (ulong)component))
    {
        return null;
    }
    return &fake.positions[0];
}

<*
 @param [&inout] world
 @param [&inout] query
*>
fn bool query_next(ecs::World* world, ecs::Query* query)
{
    FakeWorld* fake = world.backend;
    if (fake.chunks_given == fake.entities.len || !query.components[0])
    {
        return false;
    }
    if (fake.has_one_chunk)
    {
        fake.chunks_given = fake.entities.len;
        query.entities = &fake.entities;
        query.columns[0] = &fake.positions[0];
        return true;
    }
    usz at = fake.chunks_given++;
    query.entities = fake.entities[at:1];
    query.columns[0] = &fake.positions[at];
    return true;
}

<* A generic component. *>
module magic::tests::ecs::holder <Type>;

struct Holder
{
    int size;
}

<* A type that has the name of a type in a different module. *>
module magic::tests::ecs::other;

struct Position
{
    int size;
}
