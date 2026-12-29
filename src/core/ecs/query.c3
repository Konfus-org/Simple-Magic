<* What the world and an ECS gem share while a query runs. *>
module magic::ecs;
import magic;

// --- Constants and faults ---

<* The largest number of components of one query. *>
const usz MAX_COLUMNS = 8;

// --- Types ---

<* A query and its current chunk. A game uses `World.@each` and not this type. *>
struct Query
{
    ecs::ComponentId[] components; // The components that each entity must have. Not owned.
    void* cursor; // The place of the gem in the query, which the gem owns. Null if the query matches nothing.
    ecs::Entity[] entities; // The entities of the chunk. Not owned.
    // The components of the chunk: one array for each component of the query, or null for a tag. Not owned.
    void*[MAX_COLUMNS] columns; // A gem fills it, and a function pointer to a gem cannot be generic.
}
