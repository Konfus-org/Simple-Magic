<* Tests of the tagged allocator: the blocks that it gives and how it records them. *>
module magic::tests::memory;
import std::collections::list, magic;

fn void an_allocation_is_booked_against_its_tag() @test
{
    memory::Ledger ledger;
    Allocator input = ledger.allocator(INPUT);

    char* block = @take(input, 100);
    defer input.release(block, false);

    test::eq(ledger.usage_for(INPUT).live(), 100);
}

fn void an_allocation_is_not_booked_against_other_tags() @test
{
    memory::Ledger ledger;
    Allocator input = ledger.allocator(INPUT);

    char* block = @take(input, 100);
    defer input.release(block, false);

    test::eq(ledger.usage_for(MODEL).allocated, 0);
}

fn void the_total_counts_every_tag() @test
{
    memory::Ledger ledger;
    char* a = @take(ledger.allocator(INPUT), 100);
    defer ledger.allocator(INPUT).release(a, false);

    char* b = @take(ledger.allocator(MODEL), 50);
    defer ledger.allocator(MODEL).release(b, false);

    test::eq(ledger.usage.total.live(), 150);
}

fn void releasing_balances_the_books() @test
{
    memory::Ledger ledger;
    Allocator input = ledger.allocator(INPUT);
    char* block = @take(input, 100);

    input.release(block, false);

    test::eq(ledger.usage_for(INPUT).live(), 0);
}

fn void growing_books_the_new_size() @test
{
    memory::Ledger ledger;
    Allocator input = ledger.allocator(INPUT);
    char* block = @take(input, 100);

    block = @grow(input, block, 300);
    defer input.release(block, false);

    test::eq(ledger.usage_for(INPUT).live(), 300);
}

fn void growing_keeps_the_contents() @test
{
    memory::Ledger ledger;
    Allocator input = ledger.allocator(INPUT);
    char* block = @take(input, 4);
    mem::copy(block, "abcd".ptr, 4);

    block = @grow(input, block, 4096);
    defer input.release(block, false);

    test::eq((String)block[:4], "abcd");
}

fn void zeroed_memory_comes_back_zeroed() @test
{
    memory::Ledger ledger;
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
    memory::Ledger ledger;
    Allocator texture = ledger.allocator(TEXTURE);

    char* block = @take(texture, 10, 128);
    defer texture.release(block, true);

    test::eq((uptr)block % 128, (uptr)0);
}

fn void growing_an_over_aligned_block_keeps_it_aligned() @test
{
    memory::Ledger ledger;
    Allocator texture = ledger.allocator(TEXTURE);
    char* block = @take(texture, 10, 128);

    block = @grow(texture, block, 1000, 128);
    defer texture.release(block, true);

    test::eq((uptr)block % 128, (uptr)0);
}

fn void growing_to_a_larger_alignment_keeps_the_contents() @test
{
    memory::Ledger ledger;
    Allocator texture = ledger.allocator(TEXTURE);
    char* block = @take(texture, 4);
    mem::copy(block, "abcd".ptr, 4);

    block = @grow(texture, block, 1000, 256);
    defer texture.release(block, true);

    test::eq((String)block[:4], "abcd");
}

fn void a_container_given_a_tagged_allocator_is_booked() @test
{
    memory::Ledger ledger;
    List{int} numbers;
    numbers.init(ledger.allocator(LIST));
    defer numbers.free();

    for (int i = 0; i < 1000; i++) numbers.push(i);

    test::ge(ledger.usage_for(LIST).live(), 1000 * int::size);
}

fn void allocating_under_the_unknown_tag_is_warned_about() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger = { .log = log };

        char* block = @take(ledger.allocator(UNKNOWN), 8);
        defer ledger.allocator(UNKNOWN).release(block, false);

        test::eq(heard.at(0), "Allocating 8 bytes with the UNKNOWN memory tag.");
    };
}

fn void allocating_under_a_known_tag_is_not_warned_about() @test
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        memory::Ledger ledger = { .log = log };

        char* block = @take(ledger.allocator(STRING), 8);
        defer ledger.allocator(STRING).release(block, false);

        test::eq(heard.len(), 0);
    };
}

fn void growing_to_a_larger_alignment_releases_the_old_block_the_way_it_was_acquired() @test
{
    Backing backing;
    memory::Ledger ledger;
    ledger.use_backing(&backing);
    Allocator texture = ledger.allocator(TEXTURE);
    char* block = @take(texture, 4); // Not aligned.

    block = @grow(texture, block, 1000, 256);
    defer texture.release(block, true);

    test::eq(backing.released_aligned, 0);
}

fn void a_block_is_released_the_way_it_was_acquired_whatever_the_caller_says() @test
{
    Backing backing;
    memory::Ledger ledger;
    ledger.use_backing(&backing);
    Allocator texture = ledger.allocator(TEXTURE);
    char* block = @take(texture, 4); // Not aligned.

    texture.release(block, true);

    test::eq(backing.released_aligned, 0);
}
