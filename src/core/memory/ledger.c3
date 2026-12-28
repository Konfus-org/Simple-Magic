<* The ledger: the record of each tagged allocation. *>
module magic::memory;
import magic::debug;

<* The record of the bytes that each tag holds, and the allocator that gives all the memory. *>
struct Ledger
{
    // Each allocator that the ledger gives points at the ledger. Do not move it while a block is allocated.
    memory::Usage usage;
    Allocator backing;
    debug::Log* log; // The ledger logs here, if set. Not owned.
    memory::TaggedAllocator[memory::Tag::len] tags;
}

<*
 Gives the allocator that records its blocks against `tag`.

 @param [&inout] self
*>
fn Allocator Ledger.allocator(&self, memory::Tag tag)
{
    memory::TaggedAllocator* tagged = &self.tags[tag.ordinal];
    if (!tagged.ledger) *tagged = { .ledger = self, .tag = tag };
    return tagged;
}

<*
 Makes `backing` give all the memory, which is possible only while no block is allocated.

 @param [&inout] self
 @param backing : "null for the heap"
 @return "false, with no change, if a block is allocated"
*>
fn bool Ledger.use_backing(&self, Allocator backing)
{
    // A block must go back to the allocator that gave it.
    if (self.usage.total.live() > 0)
    {
        if (self.log) self.log.error("A backing allocator can only be installed while nothing is allocated.");
        return false;
    }
    self.backing = backing;
    return true;
}

<* @param [&in] self *>
fn memory::Stats Ledger.usage_for(&self, memory::Tag tag) => self.usage.tagged[tag.ordinal];

<*
 Warns about each tag that does not balance.

 @param [&in] self
 @param [&in] log
 @return "true if each allocated byte was freed"
*>
fn bool Ledger.report_leaks(&self, debug::Log* log)
{
    log.debug("Memory allocated over lifetime: %d bytes", self.usage.total.allocated);
    log.debug("Memory deallocated over lifetime: %d bytes", self.usage.total.deallocated);
    foreach (tag : memory::Tag::values)
    {
        memory::Stats stats = self.usage.tagged[tag.ordinal];
        if (stats.allocated == stats.deallocated) continue;
        log.warn(
            "  %s: %d bytes allocated, %d freed -- %d adrift",
            tag,
            stats.allocated,
            stats.deallocated,
            stats.live()
        );
    }
    return self.usage.total.allocated == self.usage.total.deallocated;
}

module magic::memory @private;
import magic::debug;

<* @param [&in] self *>
fn Allocator source(memory::Ledger* self) @inline => self.backing ?: mem;

<* @param [&inout] self *>
fn void book(memory::Ledger* self, memory::Tag tag, sz allocated, sz deallocated)
{
    memory::Stats* tagged = &self.usage.tagged[tag.ordinal];
    tagged.allocated += allocated;
    tagged.deallocated += deallocated;
    self.usage.total.allocated += allocated;
    self.usage.total.deallocated += deallocated;
}
