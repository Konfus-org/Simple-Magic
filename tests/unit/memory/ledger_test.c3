<*
 The ledger: the ledger in use, its backing allocator and its leak report.
 Each test keeps its own ledger, so no other test's traffic is counted.
*>
module magic::tests::memory;
import magic;

<* The running test's `Heard`, while it listens to the log. *>
Heard* listening;

fn void hear(log::Level level, String file, int line, String message)
{
	if (listening) listening.add(message);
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

fn void report_leaks_writes_to_the_log_in_use() @test
{
	support::@reset_ambient_after_test();
	Heard heard;
	heard.init();
	defer heard.free();
	listening = &heard;
	defer listening = null;
	Log test_log;
	test_log.init();
	defer test_log.free();
	test_log.register(&hear);
	log::use(&test_log);
	defer log::use(null);
	Ledger ledger;

	ledger.report_leaks();

	test::eq(heard.at(0), "Memory allocated over lifetime: 0 bytes");
}
