<* Ids and random numbers. *>
module magic::tests::random;
import magic;

fn void a_new_id_is_valid() @test
{
	Id id = random::new_id();

	test::eq(id.is_valid(), true);
}

fn void two_new_ids_differ() @test
{
	Id a = random::new_id();

	Id b = random::new_id();

	test::eq(a == b, false);
}

fn void an_id_equals_a_copy_of_itself() @test
{
	Id id = random::new_id();
	Id copy = id;

	bool equal = id == copy;

	test::eq(equal, true);
}

fn void the_nil_id_is_not_valid() @test
{
	Id nil = random::NIL_ID;

	test::eq(nil.is_valid(), false);
}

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
