<* The world: the entities of the app and their components, and the functions that an ECS gem can replace. *>
module magic::ecs;
import magic;

// Each entry does nothing, so the world of an app with no ECS gem stays empty.
const ecs::Api DEFAULTS = {
    .create = fn(world) => NO_ENTITY,
    .delete = fn(world, entity) {},
    .is_alive = fn(world, entity) => false,
    .register_component = fn(world, name, size, alignment) => 0,
    .add = fn(world, entity, component) => null,
    .get = fn(world, entity, component) => null,
    .remove = fn(world, entity, component) {},
    .open_query = fn(world, components) => null,
    .next_chunk = fn(world, query) => false,
    .close_query = fn(world, cursor) {},
};

<* The largest alignment of a component, which each block of the heap has. *>
const usz MAX_ALIGNMENT = 16;

<* The entity that a world does not make. *>
const ecs::Entity NO_ENTITY = 0;

<* One thing in the world. The id of a deleted entity can come back, but only after very many new entities. *>
typedef Entity @constinit = inline ulong;

<* The id that a world gives a component type. A different world can give the type a different id. *>
typedef ComponentId @constinit = inline ulong;

<* @param [&inout] world *>
alias CreateFn = fn ecs::Entity(ecs::World* world);

<* @param [&inout] world *>
alias DeleteFn = fn void(ecs::World* world, ecs::Entity entity);

<* @param [&inout] world *>
alias IsAliveFn = fn bool(ecs::World* world, ecs::Entity entity);

<*
 @param [&inout] world
 @return "the id that the name has already, or a new one; 0 if the name has a type of a different size"
*>
alias RegisterComponentFn = fn ecs::ComponentId(ecs::World* world, String name, sz size, sz alignment);

<*
 @param [&inout] world
 @return "the component of the entity, or null"
*>
alias ComponentFn = fn void*(ecs::World* world, ecs::Entity entity, ecs::ComponentId component);

<* @param [&inout] world *>
alias RemoveFn = fn void(ecs::World* world, ecs::Entity entity, ecs::ComponentId component);

<*
 @param [&inout] world
 @param [in] components
 @return "the cursor of the query, or null"
*>
alias OpenQueryFn = fn void*(ecs::World* world, ecs::ComponentId[] components);

<*
 @param [&inout] world
 @param [&inout] query
 @return "false when no chunk is left"
*>
alias NextChunkFn = fn bool(ecs::World* world, ecs::Query* query);

<*
 @param [&inout] world
 @param [inout] cursor
*>
alias CloseQueryFn = fn void(ecs::World* world, void* cursor);

<* The functions of a world. *>
struct Api
{
    ecs::CreateFn create;
    ecs::DeleteFn delete;
    ecs::IsAliveFn is_alive;
    ecs::RegisterComponentFn register_component;
    ecs::ComponentFn add; // Give the component that the entity has, or a new one that is all zero.
    ecs::ComponentFn get;
    ecs::RemoveFn remove;
    ecs::OpenQueryFn open_query;
    ecs::NextChunkFn next_chunk; // Put the next entities and their components into the query.
    ecs::CloseQueryFn close_query;
}

<* The entities of an app. A warm reload empties it, so fill it in the `on_init` hook of the program. *>
struct World
{
    ecs::Api api;
    void* backend; // The data of the implementation.
}

<*
 Makes an entity with no components.

 @param [&inout] self
 @return "NO_ENTITY if no ECS gem is loaded"
*>
fn ecs::Entity World.create(&self) => self.api.create(self);

<*
 Deletes the entity and its components. An entity that is not alive stays so.

 @param [&inout] self
*>
fn void World.delete(&self, ecs::Entity entity) => self.api.delete(self, entity);

<* @param [&inout] self *>
fn bool World.is_alive(&self, ecs::Entity entity) => self.api.is_alive(self, entity);

<*
 Gives the id of the component type `$Type`, for a query.

 The world moves and frees a component as plain bytes, so a component must not own memory.

 @param [&inout] self
*>
macro ecs::ComponentId World.component(&self, $Type)
{
    $assert $Type::alignment <= MAX_ALIGNMENT : "The alignment of a component must be 16 or less.";
    // Not the qname, which is the same for `Handle{a::Mesh}` and `Handle{b::Mesh}`.
    return self.api.register_component(self, $Type::cname, $Type::size, $Type::alignment);
}

<*
 Gives the `$Type` of the entity, or a new one that is all zero.

 @param [&inout] self
 @return "null if the entity is not alive; it is valid until a query closes, or an entity or a component changes"
*>
macro World.add(&self, ecs::Entity entity, $Type) => ($Type*)self.api.add(self, entity, self.component($Type));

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
 @return "it is valid until a query closes, or an entity or a component changes"
*>
macro World.get(&self, ecs::Entity entity, $Type) => ($Type*)self.api.get(self, entity, self.component($Type));

<* @param [&inout] self *>
macro void World.remove(&self, ecs::Entity entity, $Type) => self.api.remove(self, entity, self.component($Type));

<*
 Starts a query for each entity that has all of `components`. Close it with a `defer` on the next line.

 While a query is open, each change of an entity or of its set of components waits for the close.
 `get` thus does not find a component that `add` made in the query.

 @param [&inout] self
 @param [in] components
 @require components.len > 0 && components.len <= MAX_COLUMNS : "a query has 1 to 8 components"
*>
fn ecs::Query World.query(&self, ecs::ComponentId[] components) => {
    .world = self,
    .cursor = self.api.open_query(self, components),
};
