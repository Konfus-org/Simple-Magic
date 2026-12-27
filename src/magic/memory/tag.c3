<*
 Tagged memory accounting.

 The tag is part of the allocator: `app.memory.allocator(PLATFORM)` is a
 standard `Allocator`, so any std container (List, DString, HashMap...) can be
 handed one and its traffic is booked against that tag automatically.

   List{int} numbers;
   numbers.init(app.memory.allocator(INPUT));
   defer numbers.free();
*>
module magic::memory;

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
}

struct Stats
{
    sz allocated;
    sz deallocated;
}

<*
 Bytes still held.

 @pure
*>
fn sz Stats.live(self) => self.allocated - self.deallocated;

struct Usage
{
    Stats[Tag::len] tagged;
    Stats total;
}
