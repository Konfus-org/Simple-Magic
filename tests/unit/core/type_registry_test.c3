<* Tests of the registry of the things that belong to a type. *>
module magic::tests;
import magic;

// --- Constants and faults ---

const TypeId SAW = 1;

const TypeId AXE = 2;

// --- Types ---

struct Tool
{
    TypeId type;
    String name;
    int number;
}

// --- Public API ---

fn void find_gives_the_last_one_of_the_type() @test
{
    @with_tools(; TypeRegistry{Tool}* tools)
    {
        test::eq(tools.find(SAW).number, 3);
        test::eq(tools.find(AXE).number, 2);
        test::eq(tools.find(NO_TYPE) == null, true);
    };
}

fn void has_clash_says_if_a_different_name_has_the_same_type() @test
{
    @with_tools(; TypeRegistry{Tool}* tools)
    {
        test::eq(tools.has_clash(&&(Tool){ SAW, "Saw", 9 }), false);
        test::eq(tools.has_clash(&&(Tool){ 3, "Nail", 9 }), false);
        test::eq(tools.has_clash(&&(Tool){ SAW, "Nail", 9 }), true);
    };
}

fn void find_gives_the_last_one_with_the_name() @test
{
    @with_tools(; TypeRegistry{Tool}* tools)
    {
        test::eq(tools.find("Saw").number, 3);
        test::eq(tools.find("Saw") == tools.find(SAW), true);
        test::eq(tools.find("Nail") == null, true);
    };
}

fn void unregister_gives_the_type_to_the_one_before() @test
{
    @with_tools(; TypeRegistry{Tool}* tools)
    {
        tools.unregister({ SAW, "Saw", 3 });

        test::eq(tools.find(SAW).number, 1);
    };
}

fn void unregister_removes_only_the_same_thing_and_one_time() @test
{
    @with_tools(; TypeRegistry{Tool}* tools)
    {
        tools.register({ SAW, "Saw", 1 });

        tools.unregister({ SAW, "Saw", 9 });
        test::eq(tools.items.len(), 4);
        tools.unregister({ SAW, "Saw", 1 });

        test::eq(tools.items.len(), 3);
        test::eq(tools.items[0].number, 1); // The last one went.
        test::eq(tools.items[2].number, 3);
    };
}

// --- Private API ---

<*
 @param [&in] self
 @param [&in] other
*>
fn bool Tool.is_same(&self, Tool* other) => self.name == other.name && self.number == other.number;

<* Runs the body with two saws and an axe. The test stops if the registry keeps memory. *>
macro @with_tools(; @body(TypeRegistry{Tool}* tools))
{
    TypeRegistry{Tool} tools;
    tools.init(mem);
    defer tools.free();
    tools.register({ SAW, "Saw", 1 });
    tools.register({ AXE, "Axe", 2 });
    tools.register({ SAW, "Saw", 3 });
    @body(&tools);
}
