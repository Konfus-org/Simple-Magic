<* The world and the files that the streaming tests share. *>
module magic::tests::ecs::streaming;
import magic, magic::ecs::components;

// --- Constants and faults ---

const usz MAX_ENTITIES = 16;

const usz MAX_COMPONENTS = 8;

const ecs::EntitiesApi ENTITIES = {
    .create = &create,
    .delete = fn(world, entity) { fake_of(world).is_alive[entity - 1] = false; },
    .is_alive = fn(world, entity) => entity && fake_of(world).is_alive[entity - 1],
    .register_component = &register_component,
    .add = &add,
    .get = &get,
    .has = fn(world, entity, component) => fake_of(world).has[entity - 1][component - 1],
    .remove = fn(world, entity, component) { fake_of(world).has[entity - 1][component - 1] = false; },
    .query_start = fn(world, query) {},
    .query_next = &query_next,
    .query_end = fn(world, query) {},
};

<* A realm that streams, with three domains in a row, each with one entity. Its file is the first one. *>
const FakeFile[*] FILES = {
    {
        "a.realm",
        `{ "domain_size": 10, "stream_distance": 8, "globals": [{ "Mark": { "number": 1 }, "tags": ["sky"] }],
           "domains": [{ "domain": 7 }, { "domain": 8, "cell": [1, 0, 0] }, { "domain": 10, "cell": [2, 0, 0] }] }`
    },
    { "a.realm.meta", `{ "id": 6, "type": "Realm" }` },
    { "a.domain", `{ "entities": [{ "Mark": { "number": 7 } }] }` },
    { "a.domain.meta", `{ "id": 7, "type": "Domain" }` },
    { "b.domain", `{ "entities": [{ "Transform": { "position": [1, 2, 3] }, "Mark": { "number": 8 } }] }` },
    { "b.domain.meta", `{ "id": 8, "type": "Domain" }` },
    { "c.domain", `{ "entities": [{ "Renderer": { "model": 99, "materials": [5] }, "Mark": { "number": 10 } }] }` },
    { "c.domain.meta", `{ "id": 10, "type": "Domain" }` },
    { "c.material", "{}" },
    { "c.material.meta", `{ "id": 5, "type": "Material" }` },
};

const assets::Handle{assets::Realm} REALM = { 6 };

const assets::Handle{assets::Domain} FIRST = { 7 };

const assets::Handle{assets::Domain} SECOND = { 8 };

const assets::Handle{assets::Material} PAINT = { 5 };

// --- Types ---

<* A component that says which entity of the files it is on. *>
struct Mark
{
    int number;
    int extra;
}

struct Marked
{
    Mark* mark; // Not owned.
}

<* A world that keeps the components of a few entities. The first entity is 1, and no entity comes back. *>
struct FakeEntities
{
    ulong[16][MAX_COMPONENTS][MAX_ENTITIES] components; // The place of each component of each entity.
    bool[MAX_COMPONENTS][MAX_ENTITIES] has;
    ulong[MAX_COMPONENTS] names; // The hash of each one, because the name of a tag is in temporary memory.
    bool[MAX_ENTITIES] is_alive;
    usz count;
}

// --- Public API ---

<* Runs the body with an app that has `FILES`, a world, and `Mark` as a component of the files. *>
macro @with_world(; @body(app::Application* app, ecs::World* world, Machine* machine))
{
    FakeEntities entities; // It must outlive the app, which empties the world when it closes.
    support::@with_app(files: FILES[..]; app::Application* app, Machine* machine)
    {
        app.world.entities = ENTITIES;
        app.world.backend = &entities;
        app.world.register(ecs::component_type{Mark}(&&(Mark){ .extra = 3 }));
        @body(app, &app.world, machine);
    };
}

<*
 Puts a camera at `x`, 5 metres into the first domain of the other two directions.

 @param [&inout] world
*>
fn ecs::Entity add_camera(ecs::World* world, float x)
{
    ecs::Entity camera = world.create();
    world.set(camera, components::DEFAULT_CAMERA);
    world.set(camera, (components::Transform){ .position = { x, 5, 5 } });
    return camera;
}

<*
 Gives the entity that a file marked with `number`, or NO_ENTITY.

 @param [&inout] world
*>
fn ecs::Entity marked(ecs::World* world, int number)
{
    world.@each(Marked; ecs::Entity entity, Marked it)
    {
        if (it.mark.number == number) return entity;
    };
    return ecs::NO_ENTITY;
}

// --- Private API ---

<* @param [&in] world *>
fn FakeEntities* fake_of(ecs::World* world) => world.backend;

<* @param [&inout] world *>
fn ecs::Entity create(ecs::World* world)
{
    FakeEntities* fake = fake_of(world);
    fake.is_alive[fake.count++] = true;
    return (ecs::Entity)fake.count;
}

<* @param [&inout] world *>
fn ecs::ComponentId register_component(ecs::World* world, String name, sz size, sz alignment)
{
    ulong hash = name.hash();
    foreach (i, &known : fake_of(world).names)
    {
        if (!*known) *known = hash;
        if (*known == hash) return (ecs::ComponentId)(i + 1);
    }
    return 0;
}

<* @param [&inout] world *>
fn void* add(ecs::World* world, ecs::Entity entity, ecs::ComponentId component)
{
    fake_of(world).has[entity - 1][component - 1] = true;
    return get(world, entity, component);
}

<* @param [&inout] world *>
fn void* get(ecs::World* world, ecs::Entity entity, ecs::ComponentId component)
{
    if (!fake_of(world).has[entity - 1][component - 1]) return null;
    return &fake_of(world).components[entity - 1][component - 1];
}

<*
 Gives one entity in each chunk. The cursor of the query is the last one.

 @param [&inout] world
 @param [&inout] query
*>
fn bool query_next(ecs::World* world, ecs::Query* query)
{
    FakeEntities* fake = fake_of(world);
    usz next = (usz)(uptr)query.cursor + 1;
    while SEARCH: (next <= fake.count)
    {
        ecs::Entity entity = (ecs::Entity)next++;
        if (!fake.is_alive[entity - 1]) continue;
        foreach (i, component : query.components)
        {
            query.columns[i] = get(world, entity, component);
            if (!query.columns[i]) continue SEARCH;
        }
        query.cursor = (void*)(uptr)entity;
        query.entities = ((ecs::Entity*)&query.cursor)[:1];
        return true;
    }
    return false;
}
