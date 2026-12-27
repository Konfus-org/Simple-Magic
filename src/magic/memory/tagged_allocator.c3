<* An allocator that books what it hands out against a tag. *>
module magic::memory;

const sz HEADER @private = Header::size;

<*
 An allocator that books everything it hands out against one tag of a
 ledger, then forwards to the ledger's backing allocator.
*>
struct TaggedAllocator (Allocator)
{
    Ledger* ledger;
    Tag tag;
}

<*
 Each block carries a small header just ahead of what the caller sees: how far
 back the real block starts, whether it was acquired aligned, and how big the
 caller asked for. Release has to know the size to balance the books, and the
 Allocator interface does not pass it in; and a block must go back to the
 backing allocator the way it came, whatever the caller says.
*>
struct Header @private
{
    uint offset;
    bool aligned;
    sz size;
}

fn void*? TaggedAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
    if (self.tag == UNKNOWN && self.ledger.log)
    {
        self.ledger.log.warn("Allocating %d bytes with the UNKNOWN memory tag.", size);
    }
    sz header = header_size(alignment);
    char* block = source(self.ledger).acquire(size + header, init_type, alignment)!;
    char* ptr = block + header;
    *header_of(ptr) = { (uint)header, alignment > 0, size };
    book(self.ledger, self.tag, size, 0);
    return ptr;
}

fn void*? TaggedAllocator.resize(&self, void* old_ptr, sz new_size, sz alignment) @dynamic
{
    Header old = *header_of(old_ptr);
    sz header = header_size(alignment);
    char* block;
    if (header == old.offset)
    {
        block = source(self.ledger).resize((char*)old_ptr - old.offset, new_size + header, alignment)!;
    }
    else
    {
        // The alignment changed the header size: move the payload by hand.
        block = source(self.ledger).acquire(new_size + header, NO_ZERO, alignment)!;
        mem::copy(block + header, old_ptr, old.size < new_size ? old.size : new_size);
        // Released the way it was acquired, not the way the new block is: the two differ on Windows.
        source(self.ledger).release((char*)old_ptr - old.offset, old.aligned);
    }
    char* ptr = block + header;
    *header_of(ptr) = { (uint)header, header == old.offset ? old.aligned : alignment > 0, new_size };
    book(self.ledger, self.tag, new_size, old.size);
    return ptr;
}

fn void TaggedAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
    if (!ptr) return;
    Header header = *header_of(ptr);
    book(self.ledger, self.tag, 0, header.size);
    source(self.ledger).release((char*)ptr - header.offset, header.aligned);
}

module magic::memory @private;

fn sz header_size(sz alignment) @inline
{
    sz align = allocators::alignment_for_allocation(alignment);
    return align > HEADER ? align : HEADER;
}

fn Header* header_of(void* ptr) @inline => (Header*)ptr - 1;
