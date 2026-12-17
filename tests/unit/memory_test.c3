module magic::tests::memory;
import std::collections::list, magic;

fn void tagged_allocations_are_booked_by_tag() @test
{
	Ledger ledger;
	memory::use(&ledger);
	defer memory::use(null);

	Allocator input = memory::allocator(INPUT);
	void*? block = input.acquire(100, ZERO);
	if (catch err = block)
	{
		test::@check(false, "the INPUT allocator refused 100 bytes: %s", err);
		return;
	}
	test::eq(ledger.usage_for(INPUT).allocated, 100);
	test::eq(ledger.usage_for(INPUT).live(), 100);
	test::eq(ledger.usage_for(MODEL).allocated, 0);

	void*? grown = input.resize(block, 300);
	if (catch err = grown)
	{
		input.release(block, false);
		test::@check(false, "the INPUT allocator refused to grow to 300 bytes: %s", err);
		return;
	}
	block = grown;
	test::eq(ledger.usage_for(INPUT).live(), 300);

	input.release(block, false);
	test::eq(ledger.usage_for(INPUT).live(), 0);
	test::eq(ledger.usage.total.allocated, ledger.usage.total.deallocated);
}

fn void acquired_memory_is_zeroed_when_asked() @test
{
	Ledger ledger;

	char*? bytes = ledger.allocator(ARRAY).acquire(64, ZERO);
	if (catch err = bytes)
	{
		test::@check(false, "the ARRAY allocator refused 64 bytes: %s", err);
		return;
	}
	defer ledger.allocator(ARRAY).release(bytes, false);
	foreach (b : bytes[:64]) test::eq(b, 0);
}

fn void std_containers_take_a_tagged_allocator() @test
{
	Ledger ledger;

	List{int} numbers;
	numbers.init(ledger.allocator(LIST));
	for (int i = 0; i < 1000; i++) numbers.push(i);
	test::gt(ledger.usage_for(LIST).live(), 1000 * int::size - 1);
	test::eq(numbers[999], 999);

	numbers.free();
	test::eq(ledger.usage_for(LIST).live(), 0);
}

fn void over_aligned_allocations_are_aligned() @test
{
	Ledger ledger;

	Allocator a = ledger.allocator(TEXTURE);
	void*? block = a.acquire(10, NO_ZERO, 128);
	if (catch err = block)
	{
		test::@check(false, "the TEXTURE allocator refused 10 bytes: %s", err);
		return;
	}
	test::eq((uptr)block % 128, (uptr)0);
	void*? grown = a.resize(block, 1000, 128);
	if (catch err = grown)
	{
		a.release(block, true);
		test::@check(false, "the TEXTURE allocator refused to grow to 1000 bytes: %s", err);
		return;
	}
	block = grown;
	test::eq((uptr)block % 128, (uptr)0);
	a.release(block, true);
	test::eq(ledger.usage_for(TEXTURE).live(), 0);
}

fn void a_backing_allocator_is_only_accepted_while_nothing_is_allocated() @test
{
	Ledger ledger;
	Log silent;
	log::use(&silent);
	defer log::use(null);

	test::eq(ledger.use_backing(mem), true);
	void*? block = ledger.allocator(STRING).acquire(8, NO_ZERO);
	if (catch err = block)
	{
		test::@check(false, "the STRING allocator refused 8 bytes: %s", err);
		return;
	}
	test::eq(ledger.use_backing(mem), false);
	ledger.allocator(STRING).release(block, false);
	// Everything back, as between a warm reload's close and open: allowed again.
	test::eq(ledger.use_backing(mem), true);
}

fn void tag_names_come_from_reflection() @test
{
	test::eq(MemoryTag::names[MemoryTag.DYNAMIC_LIBRARY.ordinal], "DYNAMIC_LIBRARY");
	test::eq(MemoryTag::len, 14);
}
