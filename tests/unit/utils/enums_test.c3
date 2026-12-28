<* Tests of the search of an enum by name. *>
module magic::tests::utils;
import magic;

enum Fruit
{
    APPLE,
    PEAR,
}

fn void a_value_is_found_in_any_letter_case() @test
{
    Fruit? found = utils::@named(Fruit, "Pear");

    test::eq(found ?? Fruit.APPLE, Fruit.PEAR);
}

fn void part_of_a_name_finds_no_value() @test
{
    Fruit? found = utils::@named(Fruit, "app");

    test::@error(found, NOT_FOUND);
}
