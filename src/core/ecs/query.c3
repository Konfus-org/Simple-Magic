<* A query: the entities that have a set of components, in chunks of arrays. *>
module magic::ecs;
import magic;

<* The largest number of components of one query. *>
const usz MAX_COLUMNS = 8;

<* An open query and its current chunk. *>
struct Query
{
    ecs::World* world;
    void* cursor; // From `Api.open_query`. Null if the query matches nothing.
    ecs::Entity[] entities; // The entities of the chunk.
    void*[MAX_COLUMNS] columns; // The components of the chunk: one array for each component of the query.
}

<*
 Goes to the next chunk.

 @param [&inout] self
 @return "false when no chunk is left"
*>
fn bool Query.next(&self) => self.cursor && self.world.api.next_chunk(self.world, self);

<*
 Gives the components of the chunk, in the order of `entities`.

 @param [&in] self
 @param index : "the place of the component in the list that the query got"
 @require index < MAX_COLUMNS
*>
macro Query.column(&self, usz index, $Type) => (($Type*)self.columns[index])[:self.entities.len];

<*
 Ends the query, and does the changes that waited for it.

 @param [&inout] self
*>
fn void Query.close(&self)
{
    if (self.cursor) self.world.api.close_query(self.world, self.cursor);
    *self = {};
}
