<* The books every tagged allocation is kept in, and the ledger in use. *>
module magic::memory;
import magic::log;

<*
 The books: who allocated what, plus the allocator everything is finally
 served from.
*>
struct Ledger
{
	Usage usage;
	Allocator backing;
	TaggedAllocator[Tag::len] tags;
}

Ledger default_ledger @private;

Ledger* active @private = &default_ledger;

<*
 The ledger in use: memory is ambient, like the log, so anything can allocate
 with or without an app in hand. A gem's copy of this module is told to use
 the host's ledger.
*>
fn Ledger* current() => active;

<* @param [inout] ledger : "the ledger to book into; null for this library's own" *>
fn void use(Ledger* ledger) => active = ledger ?: &default_ledger;

<* The allocator to give anything that should be booked against `tag`, in the ledger in use. *>
fn Allocator allocator(Tag tag) => active.allocator(tag);

<*
 The allocator that books against `tag` in this ledger.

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
		log::error("A backing allocator can only be installed while nothing is allocated.");
		return false;
	}
	self.backing = backing;
	return true;
}

<* @param [&in] self *>
fn Stats Ledger.usage_for(&self, Tag tag) => self.usage.tagged[tag.ordinal];

<*
 Logs every tag whose books do not balance.

 @param [&in] self
 @return "true when everything allocated was freed"
*>
fn bool Ledger.report_leaks(&self)
{
	log::info("Memory allocated over lifetime: %d bytes", self.usage.total.allocated);
	log::info("Memory deallocated over lifetime: %d bytes", self.usage.total.deallocated);
	foreach (tag : Tag::values)
	{
		Stats stats = self.usage.tagged[tag.ordinal];
		if (stats.allocated == stats.deallocated) continue;
		log::warn("  %s: %d bytes allocated, %d freed -- %d adrift",
			tag, stats.allocated, stats.deallocated, stats.live());
	}
	return self.usage.total.allocated == self.usage.total.deallocated;
}

module magic::memory @private;

<* @param [&in] self *>
fn Allocator Ledger.source(&self) @inline => self.backing ?: mem;

<* @param [&inout] self *>
fn void Ledger.book(&self, Tag tag, sz allocated, sz deallocated)
{
	Stats* tagged = &self.usage.tagged[tag.ordinal];
	tagged.allocated += allocated;
	tagged.deallocated += deallocated;
	self.usage.total.allocated += allocated;
	self.usage.total.deallocated += deallocated;
}
