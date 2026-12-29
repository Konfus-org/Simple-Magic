<* Unique IDs. *>
module magic::tests::random;
import magic;

// --- Public API ---

fn void a_new_id_is_valid() @test
{
    random::Generator rng;
    random::Id id = rng.new_id();

    test::eq(id.is_valid(), true);
}

fn void two_new_ids_differ() @test
{
    random::Generator rng;
    random::Id a = rng.new_id();

    random::Id b = rng.new_id();

    test::eq(a == b, false);
}

fn void an_id_equals_a_copy_of_itself() @test
{
    random::Generator rng;
    random::Id id = rng.new_id();
    random::Id copy = id;

    bool equal = id == copy;

    test::eq(equal, true);
}

fn void the_nil_id_is_not_valid() @test
{
    random::Id nil = random::NIL_ID;

    test::eq(nil.is_valid(), false);
}

fn void ids_that_differ_only_in_their_low_half_are_not_equal() @test
{
    random::Id a = { .high = 1, .low = 2 };
    random::Id b = { .high = 1, .low = 3 };

    bool equal = a == b;

    test::eq(equal, false);
}

fn void ids_that_differ_only_in_their_high_half_are_not_equal() @test
{
    random::Id a = { .high = 1, .low = 2 };
    random::Id b = { .high = 4, .low = 2 };

    bool equal = a == b;

    test::eq(equal, false);
}

fn void an_id_with_only_its_low_half_set_is_valid() @test
{
    random::Id id = { .low = 1 };

    test::eq(id.is_valid(), true);
}

fn void a_new_id_is_laid_out_as_a_version_4_uuid() @test
{
    random::Generator rng;

    random::Id id = rng.new_id();

    test::eq(id.high >> 12 & 0xF, 4UL);
    test::eq(id.low >> 62, 2UL);
}
