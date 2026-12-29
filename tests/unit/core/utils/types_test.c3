<* Tests of the search of a value by name. *>
module magic::tests::utils;
import magic;

// --- Types ---

enum Fruit
{
    APPLE,
    PEAR,
}

constdef Price : int
{
    LOW = 5,
    HIGH = 9,
}

// --- Public API ---

fn void a_value_is_found_in_any_letter_case() @test
{
    Fruit? found = utils::@named(Fruit, "Pear");

    test::eq(found ?? Fruit.APPLE, Fruit.PEAR);
}

fn void a_value_of_a_constdef_is_found() @test
{
    Price? found = utils::@named(Price, "high");

    test::eq(found ?? Price.LOW, Price.HIGH);
}

fn void part_of_a_name_finds_no_value() @test
{
    Fruit? found = utils::@named(Fruit, "app");

    test::@error(found, NOT_FOUND);
}
