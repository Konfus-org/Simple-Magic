<* The world: the entities of the app and their components, and the functions that an ECS gem can replace. *>
module magic::ecs;
import std::collections::list, magic;

// --- Constants and faults ---

// Each entry does nothing, so the world of an app with no ECS gem stays empty.
const ecs::EntitiesApi DEFAULTS = {
    .create = fn(world) => NO_ENTITY,
    .delete = fn(world, entity) {},
    .is_alive = fn(world, entity) => false,
    .register_component = fn(world, name, size, alignment) => 0,
    .add = fn(world, entity, component) => null,
    .get = fn(world, entity, component) => null,
    .has = fn(world, entity, component) => false,
    .remove = fn(world, entity, component) {},
    .query_start = fn(world, query) {},
    .query_next = fn(world, query) => false,
    .query_end = fn(world, query) {},
};

<* The largest alignment of a component, which each block of the heap has. *>
const usz MAX_ALIGNMENT = 16;

<* The entity that a world does not make. *>
const ecs::Entity NO_ENTITY = 0;

// --- Types ---

<* One thing in the world. The id of a deleted entity can come back, but only after very many new entities. *>
typedef Entity @constinit = inline ulong;

<* The id that a world gives a component type or a tag. A different world can give a different id. *>
typedef ComponentId @constinit = inline ulong;

<* The functions that work on the entities of a world. *>
struct EntitiesApi
{
    ecs::CreateFn create;
    ecs::DeleteFn delete;
    ecs::IsAliveFn is_alive;
    ecs::RegisterComponentFn register_component;
    ecs::ComponentFn add; // Give the component that the entity has, or a new one that is all zero.
    ecs::ComponentFn get;
    ecs::HasFn has;
    ecs::RemoveFn remove;
    ecs::QueryFn query_start;
    ecs::QueryNextFn query_next; // Put the next entities and their components into the query.
    ecs::QueryFn query_end; // The caller can end a query that has chunks left.
}

<*
 The entities of an app, and the domains that some of them come from. A warm reload empties it, so fill it in the
 `on_init` hook of the program.
*>
struct World
{
    ecs::EntitiesApi entities;
    void* backend; // The data of the implementation. Not owned.
    assets::Registry* assets; // Not owned.
    debug::Log* log; // Not owned.

    List{ecs::DomainEntities} domains;
    ulong last_domain; // The number of domains that loaded, which gives the next one its id.
    TypeRegistry{ecs::ComponentType} component_types; // The ones that a file can name.
}

<* @param [&inout] world *>
alias CreateFn = fn ecs::Entity(ecs::World* world);

<* @param [&inout] world *>
alias DeleteFn = fn void(ecs::World* world, ecs::Entity entity);

<* @param [&inout] world *>
alias IsAliveFn = fn bool(ecs::World* world, ecs::Entity entity);

<*
 @param [&inout] world
 @param size : "0 for a tag, which has no data"
 @return "the id that the name has already, or a new one; 0 if the name has a type of a different size"
*>
alias RegisterComponentFn = fn ecs::ComponentId(ecs::World* world, String name, sz size, sz alignment);

<*
 @param [&inout] world
 @return "the component of the entity, or null, which a tag always gives"
*>
alias ComponentFn = fn void*(ecs::World* world, ecs::Entity entity, ecs::ComponentId component);

<* @param [&inout] world *>
alias HasFn = fn bool(ecs::World* world, ecs::Entity entity, ecs::ComponentId component);

<* @param [&inout] world *>
alias RemoveFn = fn void(ecs::World* world, ecs::Entity entity, ecs::ComponentId component);

<*
 The type of the functions that start and end a query. A game uses `World.@each`, which calls the three functions:

     ecs::Query query = { .components = components };
     world.entities.query_start(world, &query);
     defer world.entities.query_end(world, &query);
     while (world.entities.query_next(world, &query)) read(query.entities, query.columns);

 @param [&inout] world
 @param [&inout] query
*>
alias QueryFn = fn void(ecs::World* world, ecs::Query* query);

<*
 @param [&inout] world
 @param [&inout] query
 @return "false when no chunk is left"
*>
alias QueryNextFn = fn bool(ecs::World* world, ecs::Query* query);

// --- Public API ---

<*
 Gives the world the parts of the app that it uses, and registers the component types of the engine. The functions
 of the world stay as they are.

 @param [&inout] self
 @param [&inout] assets : "must stay in memory until the world is free"
 @param [&inout] log : "must stay in memory until the world is free"
*>
fn void World.init(&self, Allocator allocator, assets::Registry* assets, debug::Log* log)
{
    self.assets = assets;
    self.log = log;
    self.domains.init(allocator, 0);
    self.component_types.init(allocator);
    self.register_component(ecs::component_type{components::Transform}(&components::DEFAULT_TRANSFORM));
    self.register_component(ecs::component_type{components::Renderer}());
    self.register_component(ecs::component_type{components::Camera}(&components::DEFAULT_CAMERA));
    self.register_component(ecs::component_type{components::Light}(&components::DEFAULT_LIGHT));
}

<*
 @param [&inout] self
 @require self.domains.is_empty() : "each domain must be unloaded, while the gem of the entities is there"
*>
fn void World.free(&self)
{
    self.domains.free();
    self.component_types.free();
}

<*
 Makes an entity with no components.

 @param [&inout] self
 @return "NO_ENTITY if no ECS gem is loaded"
*>
fn ecs::Entity World.create(&self) => self.entities.create(self);

<*
 Deletes the entity and its components. An entity that is not alive stays so.

 @param [&inout] self
*>
fn void World.delete(&self, ecs::Entity entity) => self.entities.delete(self, entity);

<* @param [&inout] self *>
fn bool World.is_alive(&self, ecs::Entity entity) => self.entities.is_alive(self, entity);

<*
 Gives the id of the component type `$Type`, which must have its own name, such as a struct.

 The world moves and frees a component as plain bytes, so a component must not own memory.

 @param [&inout] self
*>
macro ecs::ComponentId World.component_id(&self, $Type)
{
    // An array has no module in its name, so two array types can have one name.
    $assert $Type::kind == STRUCT || $Type::kind == UNION || $Type::kind == BITSTRUCT || $Type::kind == ENUM
        || $Type::kind == TYPEDEF : "A component is a type with its own name. Put this type in a struct.";
    $assert $Type::alignment <= MAX_ALIGNMENT : "The alignment of a component must be 16 or less.";
    // Not the qname, which is the same for `Handle{a::Mesh}` and `Handle{b::Mesh}`.
    return self.entities.register_component(self, $Type::cname, $Type::size, $Type::alignment);
}

<*
 Gives the `$Type` of the entity, or a new one that is all zero.

 @param [&inout] self
 @return "null if the entity is not alive; not owned, valid until a loop ends or an entity or a component changes"
*>
macro World.add(&self, ecs::Entity entity, $Type) => ($Type*)self.entities.add(self, entity, self.component_id($Type));

<*
 Gives the entity the component `value`, in place of the one that it has.

 @param [&inout] self
 @return "false if the entity is not alive"
*>
macro bool World.set(&self, ecs::Entity entity, value)
{
    $Typeof(value)* component = self.add(entity, $Typeof(value));
    if (!component) return false;
    *component = value;
    return true;
}

<*
 Gives the `$Type` of the entity, or null.

 @param [&inout] self
 @return "not owned, valid until a loop ends or an entity or a component changes"
*>
macro World.get(&self, ecs::Entity entity, $Type) => ($Type*)self.entities.get(self, entity, self.component_id($Type));

<* @param [&inout] self *>
macro void World.remove(&self, ecs::Entity entity, $Type)
{
    self.entities.remove(self, entity, self.component_id($Type));
}

<*
 Puts the tag on the entity. The name has no meaning for the engine.

     app.world.add_tag(wolf, "enemy");
     app.world.@each_tagged("enemy"; ecs::Entity entity) { wake(entity); };

 @param [&inout] self
 @require tag.len > 0
*>
fn void World.add_tag(&self, ecs::Entity entity, String tag)
{
    self.entities.add(self, entity, self.tag_id(tag));
}

<*
 @param [&inout] self
 @require tag.len > 0
*>
fn void World.remove_tag(&self, ecs::Entity entity, String tag)
{
    self.entities.remove(self, entity, self.tag_id(tag));
}

<*
 @param [&inout] self
 @require tag.len > 0
*>
fn bool World.has_tag(&self, ecs::Entity entity, String tag)
{
    return self.entities.has(self, entity, self.tag_id(tag));
}

<*
 Runs the body for each entity that has the tag. The rules of `@each` are true here too.

 @param [&inout] self
*>
macro World.@each_tagged(&self, String tag; @body(entity))
{
    ecs::ComponentId[1] components = { self.tag_id(tag) };
    ecs::Query query = { .components = &components };
    self.entities.query_start(self, &query);
    defer self.entities.query_end(self, &query);
    while (self.entities.query_next(self, &query))
    {
        foreach (entity : query.entities) @body(entity);
    }
}

<*
 Gives the id of a tag. The space keeps the name of a tag away from the names of the component types.

 @param [&inout] self
*>
fn ecs::ComponentId World.tag_id(&self, String tag) => @pool()
{
    return self.entities.register_component(self, string::tformat("tag %s", tag), 0, 0);
}

<*
 Runs the body for each entity that has all the components that the struct `$Row` points at.

     struct Moving { Position* position; Velocity* velocity; }

     app.world.@each(Moving; ecs::Entity entity, Moving it)
     {
         it.position.x += it.velocity.x;
     };

 In the body, `return` leaves the function that has the loop. Do not use `break` or `continue` there: C3 gives them to
 the loop around the `@each`, and does not compile them if there is none. To skip an entity, use `if` and `else`.
 A change of an entity or of its set of components waits for the end of the loop. `get` thus does not find a
 component that `add` made in the loop.

 @param [&inout] self
*>
macro World.@each(&self, $Row; @body(entity, it))
{
    const usz COUNT = $Row::members.len;
    $assert COUNT > 0 && COUNT <= MAX_COLUMNS : "The struct of a query points at 1 to 8 components.";
    $Row it;
    ecs::ComponentId[COUNT] components;
    var $i = 0;
    $foreach $member : $Row::members:
        components[$i] = self.component_id($Typeof(*it.$member));
        $i++;
    $endforeach

    ecs::Query query = { .components = &components };
    self.entities.query_start(self, &query);
    defer self.entities.query_end(self, &query);
    while (self.entities.query_next(self, &query))
    {
        foreach (row, entity : query.entities)
        {
            var $column = 0;
            $foreach $member : $Row::members:
                it.$member = ($Typeof(it.$member))query.columns[$column] + row;
                $column++;
            $endforeach
            @body(entity, it);
        }
    }
}
