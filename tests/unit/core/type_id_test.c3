<* Tests of the type id. *>
module magic::tests;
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
    test::eq((ulong)magic::type_id(Tool), fnv64a::hash("magic.tests.Tool"));
}

fn void two_types_have_two_ids() @test
{
    test::ne(magic::type_id(Tool), magic::type_id(events::Event));
    test::ne(magic::type_id(Box{Tool}), magic::type_id(Box{events::Event}));
    test::ne(magic::type_id(events::WindowOpened), magic::type_id(events::WindowClosed)); // Two names for a `char`.
    test::ne(magic::type_id(Tool), magic::NO_TYPE);
}
