<* Tests of the type id. *>
module magic::tests::utils;
import std::hash::fnv64a, magic;

// --- Types ---

struct Box <Item>
{
    Item item;
}

// --- Public API ---

<* Each library that the engine loads thus gives the same id for a type. *>
fn void type_id_comes_from_the_name_of_the_type() @test
{
    test::eq((ulong)utils::type_id(Tool), fnv64a::hash("magic.tests.utils.Tool"));
}

fn void two_types_have_two_ids() @test
{
    test::ne(utils::type_id(Tool), utils::type_id(events::Event));
    test::ne(utils::type_id(Box{Tool}), utils::type_id(Box{events::Event}));
    test::ne(utils::type_id(events::WindowOpened), utils::type_id(events::WindowClosed)); // Two names for a `char`.
    test::ne(utils::type_id(Tool), utils::NO_TYPE);
}
