<* A gem that implements the world of the app with flecs. *>
module flecs;
import magic, flecs_c;

<* The parts of the app that flecs uses. *>
struct Host @private
{
    Allocator memory;
    debug::Log* log;
}

// The memory and log functions of flecs get no context, so the host cannot be in the state slot.
Host host @private;

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "flecs",
        "1.0",
        "The world of the app in flecs",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        implements: gems::@implements(
            (ecs::Api){
                .create = &create,
                .delete = &delete,
                .is_alive = &is_alive,
                .register_component = &register_component,
                .add = &add,
                .get = &get,
                .remove = &remove,
                .open_query = &open_query,
                .next_chunk = &next_chunk,
                .close_query = &close_query,
            }
        ),
        // The world holds pointers into the library of flecs.
        reload: WARM
    );
}

module flecs @private;
import magic, flecs_c;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    host = { .memory = gem.owner.memory.allocator(ENTITY), .log = &gem.owner.log };
    flecs_c::set_host(&flecs_malloc, &flecs_calloc, &flecs_realloc, &flecs_free, &write_to_magic_log);
    gem.state = (void*)flecs_c::open_world();
    gem.owner.world.backend = gem.state;
}

<* @param [&inout] gem *>
fn void on_unload(gems::Gem* gem)
{
    // A gem that took over the world has its own data there.
    if (gem.owner.world.backend == gem.state) gem.owner.world.backend = null;
    flecs_c::close_world((flecs_c::World)gem.state);
    gem.state = null;
}

<* @param [&in] world *>
macro flecs_c::World flecs_of(ecs::World* world) => (flecs_c::World)world.backend;

<* @param [&inout] world *>
fn ecs::Entity create(ecs::World* world) => (ecs::Entity)flecs_c::create(flecs_of(world));

<* @param [&inout] world *>
fn void delete(ecs::World* world, ecs::Entity entity) => flecs_c::delete(flecs_of(world), entity);

<* @param [&inout] world *>
fn bool is_alive(ecs::World* world, ecs::Entity entity) => flecs_c::is_alive(flecs_of(world), entity);

<* @param [&inout] world *>
fn ecs::ComponentId register_component(ecs::World* world, String name, sz size, sz alignment) => @pool()
{
    ulong id = flecs_c::register_component(flecs_of(world), name.zstr_tcopy(), (int)size, (int)alignment);
    if (!id) host.log.error("Component '%s' has a different size in a different part of the app.", name);
    return (ecs::ComponentId)id;
}

<* @param [&inout] world *>
fn void* add(ecs::World* world, ecs::Entity entity, ecs::ComponentId component) =>
    flecs_c::add(flecs_of(world), entity, component);

<* @param [&inout] world *>
fn void* get(ecs::World* world, ecs::Entity entity, ecs::ComponentId component) =>
    flecs_c::get(flecs_of(world), entity, component);

<* @param [&inout] world *>
fn void remove(ecs::World* world, ecs::Entity entity, ecs::ComponentId component) =>
    flecs_c::remove(flecs_of(world), entity, component);

<*
 @param [&inout] world
 @param [in] components
*>
fn void* open_query(ecs::World* world, ecs::ComponentId[] components) =>
    (void*)flecs_c::open_query(flecs_of(world), (ulong*)components.ptr, components.len);

<*
 @param [&inout] world
 @param [&inout] query
*>
fn bool next_chunk(ecs::World* world, ecs::Query* query)
{
    ulong* entities;
    int count = flecs_c::next_chunk((flecs_c::Cursor)query.cursor, &entities, &query.columns);
    query.entities = ((ecs::Entity*)entities)[:count];
    return count > 0;
}

<*
 @param [&inout] world
 @param [inout] cursor
*>
fn void close_query(ecs::World* world, void* cursor) =>
    flecs_c::close_query(flecs_of(world), (flecs_c::Cursor)cursor);

fn void* flecs_malloc(int size) => host.memory.acquire(size, NO_ZERO) ?? null;

fn void* flecs_calloc(int size) => host.memory.acquire(size, ZERO) ?? null;

<* @param [inout] ptr *>
fn void* flecs_realloc(void* ptr, int size)
{
    if (!ptr) return flecs_malloc(size);
    return host.memory.resize(ptr, size) ?? null;
}

<* @param [inout] ptr *>
fn void flecs_free(void* ptr) => host.memory.release(ptr, false);

<* @param level : "0 and more is a trace of flecs, and less than 0 is a fault" *>
fn void write_to_magic_log(int level, ZString file, int line, ZString message)
{
    debug::Level magic_level = DEBUG;
    if (level == -2) magic_level = WARN;
    if (level == -3) magic_level = ERROR;
    if (level <= -4) magic_level = FATAL;
    host.log.at(magic_level, file ? file.str_view() : "flecs", line, "[flecs] %s", message);
}
