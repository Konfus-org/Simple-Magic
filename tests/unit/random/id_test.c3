<* Unique IDs. *>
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
