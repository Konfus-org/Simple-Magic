<* The world and the files that the scene tests share. *>
module magic::tests::scene;
import magic;

// --- Constants and faults ---

const usz MAX_ENTITIES = 8;

const ecs::EntitiesApi ENTITIES = {
    .create = &create,
    .delete = fn(world, entity) { fake_of(world).is_alive[entity - 1] = false; },
    .is_alive = fn(world, entity) => fake_of(world).is_alive[entity - 1],
    .register_component = &register_component,
    .add = &component_of,
    .get = &component_of,
    .remove = fn(world, entity, component) {},
    .query_start = fn(world, query) {},
    .query_next = fn(world, query) => false,
    .query_end = fn(world, query) {},
};

<* A realm with three domains of one entity, and a domain that has no file. *>
const FakeFile[*] FILES = {
    {
        "a.realm",
        `{ "domain_size": 10,
           "domains": [{ "domain": 7 }, { "domain": 8, "cell": [1, 0, -2] }, { "domain": 99 }, { "domain": 10 }] }`
    },
    { "a.realm.meta", `{ "id": 6, "type": "Realm" }` },
    { "a.domain", `{ "entities": [{ "camera": { "far": 5 } }] }` },
    { "a.domain.meta", `{ "id": 7, "type": "Domain" }` },
    { "b.domain", `{ "entities": [{ "transform": { "position": [1, 2, 3] } }] }` },
    { "b.domain.meta", `{ "id": 8, "type": "Domain" }` },
    { "c.domain", `{ "entities": [{ "renderer": { "materials": [5] } }] }` },
    { "c.domain.meta", `{ "id": 10, "type": "Domain" }` },
    { "c.material", "{}" },
    { "c.material.meta", `{ "id": 5, "type": "Material" }` },
    { "outside.domain", "{}" },
    { "outside.domain.meta", `{ "id": 9, "type": "Domain" }` },
};

const assets::Handle{assets::Realm} REALM = { 6 };

const assets::Handle{assets::Domain} FIRST = { 7 };

const assets::Handle{assets::Domain} SECOND = { 8 };

const assets::Handle{assets::Domain} PAINTED = { 10 };

const assets::Handle{assets::Material} PAINT = { 5 };

const assets::Handle{assets::Domain} OUTSIDE = { 9 };

// --- Types ---

<* A world that keeps the components of a few entities. The first entity is 1. *>
struct FakeEntities
{
    ulong[16][3][MAX_ENTITIES] components; // The place of each component of each entity.
    String[3] names; // Not owned.
    bool[MAX_ENTITIES] is_alive;
    usz count;
}

// --- Public API ---

<* Runs the body with the scene of an app that has `FILES`, a world and an open realm. *>
macro @with_scene(; @body(app::Application* app, scene::Scene* scene, Machine* machine))
{
    FakeEntities entities; // It must outlive the app, which empties the scene when it closes.
    support::@with_app(files: FILES[..]; app::Application* app, Machine* machine)
    {
        app.world = { .entities = ENTITIES, .backend = &entities };
        test::@check(@ok(app.scene.try_open(REALM)));
        @body(app, &app.scene, machine);
    };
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
    foreach (i, &known : fake_of(world).names)
    {
        if (!known.len) *known = name;
        if (*known == name) return (ecs::ComponentId)(i + 1);
    }
    return 0;
}

<* @param [&inout] world *>
fn void* component_of(ecs::World* world, ecs::Entity entity, ecs::ComponentId component)
{
    return &fake_of(world).components[entity - 1][component - 1];
}
