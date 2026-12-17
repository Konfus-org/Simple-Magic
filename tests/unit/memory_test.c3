<*
 The memory ledger: tagged allocators that book what they hand out.
 Each test keeps its own ledger, so no other test's traffic is counted.
*>
module magic::tests::memory;
import std::collections::list, magic, magic::tests::support;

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

fn void an_allocation_is_booked_against_its_tag() @test
{
	Ledger ledger;
	Allocator input = ledger.allocator(INPUT);

	char* block = @take(input, 100);
	defer input.release(block, false);

	test::eq(ledger.usage_for(INPUT).live(), 100);
}

fn void an_allocation_is_not_booked_against_other_tags() @test
{
	Ledger ledger;
	Allocator input = ledger.allocator(INPUT);

	char* block = @take(input, 100);
	defer input.release(block, false);

	test::eq(ledger.usage_for(MODEL).allocated, 0);
}

fn void the_total_counts_every_tag() @test
{
	Ledger ledger;
	char* a = @take(ledger.allocator(INPUT), 100);
	defer ledger.allocator(INPUT).release(a, false);

	char* b = @take(ledger.allocator(MODEL), 50);
	defer ledger.allocator(MODEL).release(b, false);

	test::eq(ledger.usage.total.live(), 150);
}

fn void releasing_balances_the_books() @test
{
	Ledger ledger;
	Allocator input = ledger.allocator(INPUT);
	char* block = @take(input, 100);

	input.release(block, false);

	test::eq(ledger.usage_for(INPUT).live(), 0);
}

fn void growing_books_the_new_size() @test
{
	Ledger ledger;
	Allocator input = ledger.allocator(INPUT);
	char* block = @take(input, 100);

	block = @grow(input, block, 300);
	defer input.release(block, false);

	test::eq(ledger.usage_for(INPUT).live(), 300);
}

fn void growing_keeps_the_contents() @test
{
	Ledger ledger;
	Allocator input = ledger.allocator(INPUT);
	char* block = @take(input, 4);
	mem::copy(block, "abcd".ptr, 4);

	block = @grow(input, block, 4096);
	defer input.release(block, false);

	test::eq((String)block[:4], "abcd");
}

fn void zeroed_memory_comes_back_zeroed() @test
{
	Ledger ledger;
	Allocator array = ledger.allocator(ARRAY);

	char*? bytes = array.acquire(64, ZERO);
	if (catch err = bytes)
	{
		test::@check(false, "the allocator refused 64 bytes: %s", err);
		return;
	}
	defer array.release(bytes, false);

	foreach (b : bytes[:64]) test::eq(b, 0);
}

fn void an_over_aligned_block_is_aligned() @test
{
	Ledger ledger;
	Allocator texture = ledger.allocator(TEXTURE);

	char* block = @take(texture, 10, 128);
	defer texture.release(block, true);

	test::eq((uptr)block % 128, (uptr)0);
}

fn void growing_an_over_aligned_block_keeps_it_aligned() @test
{
	Ledger ledger;
	Allocator texture = ledger.allocator(TEXTURE);
	char* block = @take(texture, 10, 128);

	block = @grow(texture, block, 1000, 128);
	defer texture.release(block, true);

	test::eq((uptr)block % 128, (uptr)0);
}

fn void growing_to_a_larger_alignment_keeps_the_contents() @test
{
	Ledger ledger;
	Allocator texture = ledger.allocator(TEXTURE);
	char* block = @take(texture, 4);
	mem::copy(block, "abcd".ptr, 4);

	block = @grow(texture, block, 1000, 256);
	defer texture.release(block, true);

	test::eq((String)block[:4], "abcd");
}

fn void a_container_given_a_tagged_allocator_is_booked() @test
{
	Ledger ledger;
	List{int} numbers;
	numbers.init(ledger.allocator(LIST));
	defer numbers.free();

	for (int i = 0; i < 1000; i++) numbers.push(i);

	test::ge(ledger.usage_for(LIST).live(), 1000 * int::size);
}

fn void the_module_allocator_books_into_the_ledger_in_use() @test
{
	support::@reset_ambient_after_test();
	Ledger ledger;
	memory::use(&ledger);
	defer memory::use(null);

	char* block = @take(memory::allocator(STRING), 8);
	defer memory::allocator(STRING).release(block, false);

	test::eq(ledger.usage_for(STRING).live(), 8);
}

fn void allocations_come_from_the_backing_allocator() @test
{
	Ledger ledger;
	CountingAllocator counting;
	ledger.use_backing(&counting);

	char* block = @take(ledger.allocator(STRING), 8);
	defer ledger.allocator(STRING).release(block, false);

	test::eq(counting.acquired, (usz)1);
}

fn void a_backing_allocator_is_accepted_while_nothing_is_allocated() @test
{
	Ledger ledger;
	CountingAllocator counting;

	bool accepted = ledger.use_backing(&counting);

	test::eq(accepted, true);
}

fn void a_backing_allocator_is_refused_while_anything_is_allocated() @test
{
	Ledger ledger;
	char* block = @take(ledger.allocator(STRING), 8);
	defer ledger.allocator(STRING).release(block, false);
	CountingAllocator counting;

	bool accepted = ledger.use_backing(&counting);

	test::eq(accepted, false);
}

fn void report_leaks_passes_balanced_books() @test
{
	Ledger ledger;
	ledger.allocator(STRING).release(@take(ledger.allocator(STRING), 8), false);

	bool balanced = ledger.report_leaks();

	test::eq(balanced, true);
}

fn void report_leaks_fails_unbalanced_books() @test
{
	Ledger ledger;
	char* block = @take(ledger.allocator(STRING), 8);
	defer ledger.allocator(STRING).release(block, false);

	bool balanced = ledger.report_leaks();

	test::eq(balanced, false);
}
