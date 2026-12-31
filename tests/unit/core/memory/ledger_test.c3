<* Tests of the ledger: its tagged allocators, its backing allocator and its leak report. *>
module magic::tests::memory;
import magic;

// --- Constants and faults ---

const int THREAD_BLOCKS = 200_000; // Enough that two threads meet in each run.

// --- Public API ---

fn void a_tags_allocator_books_against_that_tag() @test
{
    memory::Ledger ledger;

    char* block = @take(ledger.allocator(STRING), 8);
    defer ledger.allocator(STRING).release(block, false);

    test::eq(ledger.usage_for(STRING).live(), 8);
}

fn void a_tags_allocator_books_nothing_against_another_tag() @test
{
    memory::Ledger ledger;

    char* block = @take(ledger.allocator(STRING), 8);
    defer ledger.allocator(STRING).release(block, false);

    test::eq(ledger.usage_for(EVENT).live(), 0);
}

fn void allocations_come_from_the_backing_allocator() @test
{
    Backing counting;
    memory::Ledger ledger;
    ledger.init(&counting);

    char* block = @take(ledger.allocator(STRING), 8);
    defer ledger.allocator(STRING).release(block, false);

    test::eq(counting.acquired, 1);
}

fn void an_allocator_gets_the_type_that_the_ledger_was_given() @test
{
    memory::Ledger ledger;
    ledger.init({}, Backing::typeid);

    Allocator allocator = ledger.allocator(STRING);

    test::eq(allocator.type == Backing::typeid, true);
}

fn void free_warns_about_nothing_when_the_books_balance() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger;
        ledger.init({});
        ledger.allocator(STRING).release(@take(ledger.allocator(STRING), 8), false);

        ledger.free(log, "a test");

        test::eq(heard.count("adrift"), 0);
    };
}

fn void free_names_the_tag_that_leaked() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger;
        ledger.init({});
        // One tag is adrift but the total balances, because a total that does not balance stops the test.
        ledger.usage.tagged[memory::Tag.STRING.ordinal].allocated += 8;

        ledger.free(log, "a test");

        test::eq(heard.count("STRING: 8 bytes allocated, 0 freed -- 8 adrift"), 1);
    };
}

fn void two_threads_that_allocate_leave_the_books_right() @test
{
    memory::Ledger ledger;
    platform::Threads threads = { .api = platform::THREADS_DEFAULTS };
    threads.init(mem);
    // Before the threads, because the first call for a tag fills in its allocator.
    Allocator[2] allocators = { ledger.allocator(PLATFORM), ledger.allocator(ENTITY) };
    platform::Thread[2] workers;

    foreach (i, &worker : workers) threads.try_start(worker, &allocate_and_free, &allocators[i])!!;
    foreach (&worker : workers) threads.try_join(worker)!!;

    test::eq(ledger.usage.total.allocated, (sz)(2 * THREAD_BLOCKS * 24));
    test::eq(ledger.usage.total.deallocated, (sz)(2 * THREAD_BLOCKS * 24));
}

// --- Private API ---

<* @param [&in] allocator *>
fn void allocate_and_free(Allocator* allocator)
{
    for (int i; i < THREAD_BLOCKS; i++) alloc::free(*allocator, alloc::malloc(*allocator, 24));
}
