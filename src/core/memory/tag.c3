<* The tags of the ledger. *>
module magic::memory;

// --- Types ---

<* The use of a block of memory. *>
enum Tag : char
{
    UNKNOWN,
    ARRAY,
    LIST,
    STRING,
    APPLICATION,
    EVENT,
    LOGGING,
    PLATFORM,
    INPUT,
    RENDERING,
    DYNAMIC_LIBRARY,
    TEXTURE,
    MATERIAL,
    MODEL,
    ENTITY,
    ASSET,
}

<* The bytes that were allocated and freed. *>
struct Stats
{
    sz allocated;
    sz deallocated;
}

<* The stats of each tag, and of all the tags together. *>
struct Usage
{
    memory::Stats[memory::Tag::len] tagged;
    memory::Stats total;
}

// --- Methods and internal helpers ---

<*
 Gives the bytes that are not freed.

 @pure
*>
fn sz Stats.live(self) => self.allocated - self.deallocated;
