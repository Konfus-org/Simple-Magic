<* What the memory tests share: blocks to take and grow. *>
module magic::tests::memory;

// --- Public API ---

<*
 `size` bytes from the allocator, failing the test if it refuses.

 @require size > 0
*>
macro char* @take(Allocator allocator, sz size, sz alignment = 0)
{
    char*? block = allocator.acquire(size, NO_ZERO, alignment);
    if (catch err = block)
    {
        test::@check(false, "the allocator refused %d bytes: %s", size, err);
    }
    return block ?? null;
}

<*
 Grows the block to `size`, and fails the test if the allocator refuses.

 @param [&inout] block
 @require size > 0
*>
macro char* @grow(Allocator allocator, char* block, sz size, sz alignment = 0)
{
    char*? grown = allocator.resize(block, size, alignment);
    if (catch err = grown)
    {
        test::@check(false, "the allocator refused to grow to %d bytes: %s", size, err);
    }
    return grown ?? null;
}
