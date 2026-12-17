<* What the memory tests share: a backing allocator that counts, and blocks to take and grow. *>
module magic::tests::memory;

<* An allocator that is the heap with a tally on the side. *>
struct CountingAllocator (Allocator)
{
	usz acquired;
}

<* @param [&inout] self *>
fn void*? CountingAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
	self.acquired++;
	return mem.acquire(size, init_type, alignment);
}

fn void*? CountingAllocator.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic
	=> mem.resize(ptr, new_size, alignment);

fn void CountingAllocator.release(&self, void* ptr, bool aligned) @dynamic => mem.release(ptr, aligned);

<*
 `size` bytes from the allocator, failing the test if it refuses.

 @require size > 0
*>
macro char* @take(Allocator allocator, sz size, sz alignment = 0)
{
	char*? block = allocator.acquire(size, NO_ZERO, alignment);
	if (catch err = block) test::@check(false, "the allocator refused %d bytes: %s", size, err);
	return block ?? null;
}

<*
 The block grown to `size`, failing the test if the allocator refuses.

 @require size > 0
*>
macro char* @grow(Allocator allocator, char* block, sz size, sz alignment = 0)
{
	char*? grown = allocator.resize(block, size, alignment);
	if (catch err = grown) test::@check(false, "the allocator refused to grow to %d bytes: %s", size, err);
	return grown ?? null;
}
