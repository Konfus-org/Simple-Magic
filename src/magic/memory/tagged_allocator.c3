<* An allocator that books what it hands out against a tag. *>
module magic::memory;

<*
 An allocator that books everything it hands out against one tag of a
 ledger, then forwards to the ledger's backing allocator.
*>
struct TaggedAllocator (Allocator)
{
	Ledger* ledger;
	Tag tag;
}

module magic::memory @private;
import magic::log;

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
