<* The books every tagged allocation is kept in. *>
module magic::memory;
import magic::log;

<*
 The books: who allocated what, plus the allocator everything is finally
 served from. The app owns one, `app.memory`; allocators it hands out point
 back at it, so it must stay where it is while anything is allocated.
*>
struct Ledger
{
    Usage usage;
    Allocator backing;
    Log* log; // Where the ledger says what it refuses or warns about, if set. Not owned.
    TaggedAllocator[Tag::len] tags;
}

<*
 The allocator to give anything that should be booked against `tag`.

 @param [&inout] self
*>
fn Allocator Ledger.allocator(&self, Tag tag)
{
    TaggedAllocator* tagged = &self.tags[tag.ordinal];
    if (!tagged.ledger) *tagged = { .ledger = self, .tag = tag };
    return tagged;
}

<*
 Serve every allocation from `backing` instead of the heap. Only allowed
 while nothing is allocated (before the first allocation, or between a warm
 reload's close and open): memory already handed out must go back to the
 allocator it came from. Null resets to the heap.

 @param [&inout] self
 @return "false (and nothing changed) if anything is still allocated"
*>
fn bool Ledger.use_backing(&self, Allocator backing)
{
    if (self.usage.total.live() > 0)
    {
        if (self.log) self.log.error("A backing allocator can only be installed while nothing is allocated.");
        return false;
    }
    self.backing = backing;
    return true;
}

<* @param [&in] self *>
fn Stats Ledger.usage_for(&self, Tag tag) => self.usage.tagged[tag.ordinal];

<*
 Warns about every tag whose books do not balance; the lifetime totals are
 logged at debug level.

 @param [&in] self
 @param [&in] log
 @return "true when everything allocated was freed"
*>
fn bool Ledger.report_leaks(&self, Log* log)
{
    log.debug("Memory allocated over lifetime: %d bytes", self.usage.total.allocated);
    log.debug("Memory deallocated over lifetime: %d bytes", self.usage.total.deallocated);
    foreach (tag : Tag::values)
    {
        Stats stats = self.usage.tagged[tag.ordinal];
        if (stats.allocated == stats.deallocated) continue;
        log.warn("  %s: %d bytes allocated, %d freed -- %d adrift",
            tag, stats.allocated, stats.deallocated, stats.live());
    }
    return self.usage.total.allocated == self.usage.total.deallocated;
}

module magic::memory @private;
import magic::log;

<* @param [&in] self *>
fn Allocator source(Ledger* self) @inline => self.backing ?: mem;

<* @param [&inout] self *>
fn void book(Ledger* self, Tag tag, sz allocated, sz deallocated)
{
    Stats* tagged = &self.usage.tagged[tag.ordinal];
    tagged.allocated += allocated;
    tagged.deallocated += deallocated;
    self.usage.total.allocated += allocated;
    self.usage.total.deallocated += deallocated;
}
