<* Random number generators. *>
module magic::tests::random;
import magic;

fn void fill_bytes_fills_the_buffer() @test
{
	Random rng;
	char[64] bytes;

	rng.fill_bytes(&bytes);

	// All 64 left zero by a working generator: a 1 in 2^512 chance.
	bool any_set;
	foreach (b : bytes) any_set |= b != 0;
	test::eq(any_set, true);
}

fn void two_generators_are_seeded_apart() @test
{
	Random a;
	Random b;

	ulong first = a.next_ulong();

	test::ne(first, b.next_ulong());
}
