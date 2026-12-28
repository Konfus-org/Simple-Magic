<* Tests of the ledger: its tagged allocators, its backing allocator and its leak report. *>
module magic::tests::memory;
import magic;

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
    memory::Ledger ledger;
    Backing counting;
    ledger.backing = &counting;

    char* block = @take(ledger.allocator(STRING), 8);
    defer ledger.allocator(STRING).release(block, false);

    test::eq(counting.acquired, 1);
}

fn void report_leaks_passes_balanced_books() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger;
        ledger.allocator(STRING).release(@take(ledger.allocator(STRING), 8), false);

        bool balanced = ledger.report_leaks(log);

        test::eq(balanced, true);
    };
}

fn void report_leaks_fails_unbalanced_books() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger;
        char* block = @take(ledger.allocator(STRING), 8);
        defer ledger.allocator(STRING).release(block, false);

        bool balanced = ledger.report_leaks(log);

        test::eq(balanced, false);
    };
}

fn void report_leaks_warns_about_nothing_when_the_books_balance() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger;
        ledger.allocator(STRING).release(@take(ledger.allocator(STRING), 8), false);

        ledger.report_leaks(log);

        test::eq(heard.count("adrift"), 0);
    };
}

fn void report_leaks_names_the_tag_that_leaked() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger;
        char* block = @take(ledger.allocator(STRING), 8);
        defer ledger.allocator(STRING).release(block, false);

        ledger.report_leaks(log);

        test::eq(heard.count("STRING: 8 bytes allocated, 0 freed -- 8 adrift"), 1);
    };
}
