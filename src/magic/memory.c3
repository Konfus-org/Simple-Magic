<*
 Tagged memory accounting.

 The C engine had its own mg_alloc/mg_free taking a tag on every call. Here
 the tag is part of the allocator instead: `memory::allocator(PLATFORM)` is a
 standard `Allocator`, so any std container (List, DString, HashMap...) can be
 handed one and its traffic is booked against that tag automatically.

   List{int} numbers;
   numbers.init(memory::allocator(INPUT));
   defer numbers.free();
*>
module magic::memory;
import std::core::mem::allocators, magic::log;

enum MemoryTag : char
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

struct MemoryStats
{
	sz allocated;
	sz deallocated;
}

<*
 Bytes still held.

 @pure
*>
fn sz MemoryStats.live(self) => self.allocated - self.deallocated;

struct MemoryUsage
{
	MemoryStats[MemoryTag::len] tagged;
	MemoryStats total;
}

<*
 An allocator that books everything it hands out against one tag of a
 ledger, then forwards to the ledger's backing allocator.
*>
struct TaggedAllocator (Allocator)
{
	Ledger* ledger;
	MemoryTag tag;
}

<*
 The books: who allocated what, plus the allocator everything is finally
 served from.
*>
struct Ledger
{
	MemoryUsage usage;
	Allocator backing;
	TaggedAllocator[MemoryTag::len] tags;
}

Ledger default_ledger @private;
Ledger* active @private = &default_ledger;

<*
 The ledger in use: memory is ambient, like the log, so anything can allocate
 with or without an app in hand. A gem's copy of this module is bound to the
 host's ledger.
*>
fn Ledger* current() => active;

<* @param [inout] ledger : "the ledger to book into; null for this image's own" *>
fn void use(Ledger* ledger) => active = ledger ?: &default_ledger;

<* The allocator to give anything that should be booked against `tag`, in the ledger in use. *>
fn Allocator allocator(MemoryTag tag) => active.allocator(tag);

<*
 The allocator that books against `tag` in this ledger.

 @param [&inout] self
*>
fn Allocator Ledger.allocator(&self, MemoryTag tag)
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
fn MemoryStats Ledger.usage_for(&self, MemoryTag tag) => self.usage.tagged[tag.ordinal];

<*
 Logs every tag whose books do not balance.

 @param [&in] self
 @return "true when everything allocated was freed"
*>
fn bool Ledger.report_leaks(&self)
{
	log::info("Memory allocated over lifetime: %d bytes", self.usage.total.allocated);
	log::info("Memory deallocated over lifetime: %d bytes", self.usage.total.deallocated);
	foreach (tag : MemoryTag::values)
	{
		MemoryStats stats = self.usage.tagged[tag.ordinal];
		if (stats.allocated == stats.deallocated) continue;
		log::warn("  %s: %d bytes allocated, %d freed -- %d adrift",
			tag, stats.allocated, stats.deallocated, stats.live());
	}
	return self.usage.total.allocated == self.usage.total.deallocated;
}

module magic::memory @private;
import std::core::mem::allocators, magic::log;

<*
 Each block carries a small header just ahead of what the caller sees: how far
 back the real block starts, and how big the caller asked for. Release has to
 know the size to balance the books, and the Allocator interface does not pass
 it in.
*>
struct Header
{
	sz offset;
	sz size;
}

const sz HEADER = Header::size;

fn sz header_size(sz alignment) @inline
{
	sz align = allocators::alignment_for_allocation(alignment);
	return align > HEADER ? align : HEADER;
}

fn Header* header_of(void* ptr) @inline => (Header*)ptr - 1;

<* @param [&in] self *>
fn Allocator Ledger.source(&self) @inline => self.backing ?: mem;

<* @param [&inout] self *>
fn void Ledger.book(&self, MemoryTag tag, sz allocated, sz deallocated)
{
	MemoryStats* tagged = &self.usage.tagged[tag.ordinal];
	tagged.allocated += allocated;
	tagged.deallocated += deallocated;
	self.usage.total.allocated += allocated;
	self.usage.total.deallocated += deallocated;
}

fn void*? TaggedAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
	if (self.tag == UNKNOWN) log::warn("Allocating %d bytes with the UNKNOWN memory tag.", size);
	sz header = header_size(alignment);
	char* block = self.ledger.source().acquire(size + header, init_type, alignment)!;
	char* ptr = block + header;
	*header_of(ptr) = { header, size };
	self.ledger.book(self.tag, size, 0);
	return ptr;
}

fn void*? TaggedAllocator.resize(&self, void* old_ptr, sz new_size, sz alignment) @dynamic
{
	Header old = *header_of(old_ptr);
	sz header = header_size(alignment);
	char* block;
	if (header == old.offset)
	{
		block = self.ledger.source().resize((char*)old_ptr - old.offset, new_size + header, alignment)!;
	}
	else
	{
		// The alignment changed the header size: move the payload by hand.
		block = self.ledger.source().acquire(new_size + header, NO_ZERO, alignment)!;
		mem::copy(block + header, old_ptr, old.size < new_size ? old.size : new_size);
		self.ledger.source().release((char*)old_ptr - old.offset, alignment > 0);
	}
	char* ptr = block + header;
	*header_of(ptr) = { header, new_size };
	self.ledger.book(self.tag, new_size, old.size);
	return ptr;
}

fn void TaggedAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
	if (!ptr) return;
	Header header = *header_of(ptr);
	self.ledger.book(self.tag, 0, header.size);
	self.ledger.source().release((char*)ptr - header.offset, aligned);
}
