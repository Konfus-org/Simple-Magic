<* The ledger: the record of each tagged allocation. *>
module magic::memory;
import magic::debug;

<* The record of the bytes that each tag holds, and the allocator that gives all the memory. *>
struct Ledger
{
    // Each allocator that the ledger gives points at the ledger. Do not move it while a block is allocated.
    memory::Usage usage;
    Allocator backing; // The heap if it is empty. Set it before the first allocation: a block goes back to its source.
    debug::Log* log; // The ledger logs here, if set. Not owned.
    memory::TaggedAllocator[memory::Tag::len] tags;
}

<*
 @param [&out] self
 @param backing : "gives all the memory; the heap if it is empty"
 @param [&in] log : "gets the leak report"
*>
fn void Ledger.init(&self, Allocator backing, debug::Log* log) => *self = { .backing = backing, .log = log };

<*
 Warns about each tag that does not balance, and stops the app if there is a leak.

 @param [&inout] self
 @require self.log != null : "the ledger has no init"
*>
fn void Ledger.free(&self)
{
    memory::Stats total = self.usage.total;
    self.log.debug("Memory allocated over lifetime: %d bytes", total.allocated);
    self.log.debug("Memory deallocated over lifetime: %d bytes", total.deallocated);
    foreach (tag : memory::Tag::values)
    {
        memory::Stats stats = self.usage_for(tag);
        if (stats.live() == 0) continue;
        self.log.warn(
            "  %s: %d bytes allocated, %d freed -- %d adrift",
            tag,
            stats.allocated,
            stats.deallocated,
            stats.live()
        );
    }
    debug::@assert_true(self.log, total.live() == 0, "Memory leak! %d bytes were not freed.", total.live());
    *self = {};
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

<* @param [&in] self *>
fn memory::Stats Ledger.usage_for(&self, memory::Tag tag) => self.usage.tagged[tag.ordinal];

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
