<* The ledger: the record of each tagged allocation. *>
module magic::memory;
import magic::debug;

// --- Types ---

<* The record of the bytes that each tag holds, and the allocator that gives all the memory. *>
struct Ledger
{
    // Each allocator that the ledger gives points at the ledger. Do not move it while a block is allocated.
    memory::Usage usage;
    Allocator backing; // The heap if it is empty. Set it before the first allocation: a block goes back to its source.
    memory::TaggedAllocator[memory::Tag::len] tags;
    // The type data that each allocator gets. A gem has its own copy, which closes with its library, so an allocator
    // with that copy could not stay across a hot reload.
    typeid allocator_type;
}

// --- Public API ---

<*
 @param [&out] self
 @param backing : "gives all the memory; the heap if it is empty"
 @param allocator_type : "of a `TaggedAllocator`; the one of the first caller of `allocator` if it is empty"
*>
fn void Ledger.init(&self, Allocator backing, typeid allocator_type = {})
{
    *self = { .backing = backing, .allocator_type = allocator_type };
}

<*
 Warns about each tag that does not balance, and stops the app if there is a leak.

 @param [&inout] self
 @param [&inout] log
 @param owner : "who used the memory, for the log"
*>
fn void Ledger.free(&self, debug::Log* log, String owner)
{
    memory::Stats total = self.usage.total;
    log.trace("Memory of %s: %d bytes allocated, %d freed", owner, total.allocated, total.deallocated);
    foreach (tag : memory::Tag::values)
    {
        memory::Stats stats = self.usage_for(tag);
        if (stats.live() == 0) continue;
        log.warn(
            "  %s: %d bytes allocated, %d freed -- %d adrift",
            tag,
            stats.allocated,
            stats.deallocated,
            stats.live()
        );
    }

    debug::@assert_true(log, total.live() == 0, "Memory leak! %s did not free %d bytes.", owner, total.live());
    *self = {};
}

<*
 Gives the allocator that records its blocks against `tag`.

 @param [&inout] self
 @require tag != UNKNOWN : "each block has a tag"
*>
fn Allocator Ledger.allocator(&self, memory::Tag tag)
{
    memory::TaggedAllocator* tagged = &self.tags[tag.ordinal];
    if (!tagged.ledger) *tagged = { .ledger = self, .tag = tag };
    if (!self.allocator_type)
    {
        self.allocator_type = memory::TaggedAllocator::typeid;
    }
    return (Allocator)any_make(tagged, self.allocator_type);
}

<* @param [&in] self *>
fn memory::Stats Ledger.usage_for(&self, memory::Tag tag) => self.usage.tagged[tag.ordinal];

// --- Private API ---

module magic::memory @private;
import std::atomic, magic::debug;

<* @param [&in] self *>
fn Allocator Ledger.source(&self) @inline => self.backing ?: mem;

<*
 Any thread can call it, because a library can allocate on a thread of its own, such as SDL for the controllers.

 @param [&inout] self
*>
fn void Ledger.book(&self, memory::Tag tag, sz allocated, sz deallocated)
{
    memory::Stats* tagged = &self.usage.tagged[tag.ordinal];
    // RELAXED, because each number is only a sum.
    atomic::fetch_add(&tagged.allocated, allocated, RELAXED);
    atomic::fetch_add(&tagged.deallocated, deallocated, RELAXED);
    atomic::fetch_add(&self.usage.total.allocated, allocated, RELAXED);
    atomic::fetch_add(&self.usage.total.deallocated, deallocated, RELAXED);
}
