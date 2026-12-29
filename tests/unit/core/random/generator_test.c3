<* Tests of the random number generator. *>
module magic::tests::random;
import magic;

// --- Public API ---

fn void fill_bytes_fills_the_buffer() @test
{
    random::Generator rng;
    char[64] bytes;

    rng.fill_bytes(&bytes);

    // All 64 left zero by a working generator: a 1 in 2^512 chance.
    bool any_set;
    foreach (b : bytes) any_set |= b != 0;
    test::eq(any_set, true);
}

fn void two_generators_are_seeded_apart() @test
{
    random::Generator a;
    random::Generator b;

    ulong first = a.next_ulong();

    test::ne(first, b.next_ulong());
}

fn void a_generator_does_not_repeat_itself() @test
{
    random::Generator rng;

    uint first = rng.next_uint();

    // Four draws all equal to the first from a working generator: a 1 in 2^128 chance.
    bool moved_on;
    for (int i; i < 4; i++) moved_on |= rng.next_uint() != first;
    test::eq(moved_on, true);
}
