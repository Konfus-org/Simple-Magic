<* An allocator that books what it hands out against a tag. *>
module magic::memory;

// --- Constants and faults ---

const sz HEADER @private = memory::Header::size;

// --- Types ---

<* An allocator that records each block against one tag of a ledger, and gets the memory from the ledger. *>
struct TaggedAllocator (Allocator)
{
    memory::Ledger* ledger;
    memory::Tag tag;
}

<* The data that each block has immediately before the memory of the caller. *>
struct Header @private
{
    sz size; // The `Allocator` interface does not give the size to `release`, and the ledger needs it.
    uint offset; // From the start of the real block.
    bool is_aligned; // A block goes back to the backing allocator in the same way that it came.
}

// --- Public API ---

<* @param [&inout] self *>
fn void*? TaggedAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
    sz header = header_size(alignment);
    char* block = self.ledger.source().acquire(size + header, init_type, alignment)!;
    char* ptr = block + header;
    *header_of(ptr) = { .size = size, .offset = (uint)header, .is_aligned = alignment > 0 };
    self.ledger.book(self.tag, size, 0);
    return ptr;
}

<*
 @param [&inout] self
 @param [&inout] old_ptr
*>
fn void*? TaggedAllocator.resize(&self, void* old_ptr, sz new_size, sz alignment) @dynamic
{
    memory::Header old = *header_of(old_ptr);
    sz header = header_size(alignment);
    char* block;
    if (header == old.offset)
    {
        block = self.ledger.source().resize((char*)old_ptr - old.offset, new_size + header, alignment)!;
    }
    else
    {
        // The new alignment gives a header of a different size, so the data moves to a new block.
        block = self.ledger.source().acquire(new_size + header, NO_ZERO, alignment)!;
        mem::copy(block + header, old_ptr, old.size < new_size ? old.size : new_size);
        // On Windows, an aligned block and an unaligned block have different release functions.
        self.ledger.source().release((char*)old_ptr - old.offset, old.is_aligned);
    }

    char* ptr = block + header;
    *header_of(ptr) = {
        .size = new_size,
        .offset = (uint)header,
        .is_aligned = header == old.offset ? old.is_aligned : alignment > 0,
    };
    self.ledger.book(self.tag, new_size, old.size);
    return ptr;
}

<*
 @param [&inout] self
 @param [inout] ptr
*>
fn void TaggedAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
    if (!ptr) return;
    memory::Header header = *header_of(ptr);
    self.ledger.book(self.tag, 0, header.size);
    self.ledger.source().release((char*)ptr - header.offset, header.is_aligned);
}

// --- Private API ---

module magic::memory @private;

fn sz header_size(sz alignment) @inline
{
    sz align = allocators::alignment_for_allocation(alignment);
    return align > HEADER ? align : HEADER;
}

<* @param [&in] ptr *>
fn memory::Header* header_of(void* ptr) @inline => (memory::Header*)ptr - 1;
