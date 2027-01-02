<* Tests of the registry of the things that have a name. *>
module magic::tests::utils;
import magic;

// --- Types ---

struct Tool
{
    String name;
    int number;
}

// --- Public API ---

fn void find_gives_the_last_one_with_the_name() @test
{
    @with_tools(; utils::NameRegistry{Tool}* tools)
    {
        test::eq(tools.find("magic.Saw").number, 3);
        test::eq(tools.find("magic.Axe").number, 2);
        test::eq(tools.find("Saw") == null, true);
    };
}

fn void find_short_gives_the_last_one_with_the_name_after_the_module() @test
{
    @with_tools(; utils::NameRegistry{Tool}* tools)
    {
        test::eq(tools.find_short("Saw").number, 3);
        test::eq(tools.find_short("magic.Saw") == null, true);
    };
}

fn void unregister_gives_the_name_to_the_one_before() @test
{
    @with_tools(; utils::NameRegistry{Tool}* tools)
    {
        tools.unregister({ "magic.Saw", 3 });

        test::eq(tools.find("magic.Saw").number, 1);
    };
}

fn void unregister_removes_only_the_same_thing_and_one_time() @test
{
    @with_tools(; utils::NameRegistry{Tool}* tools)
    {
        tools.register({ "magic.Saw", 1 });

        tools.unregister({ "magic.Saw", 9 });
        test::eq(tools.items.len(), 4);
        tools.unregister({ "magic.Saw", 1 });

        test::eq(tools.items.len(), 3);
        test::eq(tools.items[0].number, 1); // The last one went.
        test::eq(tools.items[2].number, 3);
    };
}

fn void short_name_is_the_part_after_the_module() @test
{
    test::eq(utils::short_name("magic.assets.Model"), "Model");
    test::eq(utils::short_name("bake"), "bake");
}

// --- Private API ---

<*
 @param [&in] self
 @param [&in] other
*>
fn bool Tool.is_same(&self, Tool* other) => self.name == other.name && self.number == other.number;

<* Runs the body with two saws and an axe. The test stops if the registry keeps memory. *>
macro @with_tools(; @body(utils::NameRegistry{Tool}* tools))
{
    utils::NameRegistry{Tool} tools;
    tools.init(mem);
    defer tools.free();
    tools.register({ "magic.Saw", 1 });
    tools.register({ "magic.Axe", 2 });
    tools.register({ "magic.Saw", 3 });
    @body(&tools);
}
