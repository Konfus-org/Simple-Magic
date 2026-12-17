module magic::tests::random;
import magic;

fn void ids_are_valid_and_distinct() @test
{
	Id a = random::new_id();
	Id b = random::new_id();
	test::eq(a.is_valid(), true);
	test::eq(a == b, false);
	test::eq(a == a, true);
	test::eq(random::NIL_ID.is_valid(), false);
}

fn void random_bytes_fill_the_buffer() @test
{
	Random rng;
	char[64] bytes;
	rng.fill_bytes(&bytes);
	bool any_set;
	foreach (b : bytes) any_set |= b != 0;
	test::eq(any_set, true);
}
