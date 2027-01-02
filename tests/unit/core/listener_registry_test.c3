<* Tests of the registry of the things that hear of something. *>
module magic::tests;
import magic;

// --- Types ---

struct Ear
{
    String name;
    ulong number;
    int size;
}

// --- Public API ---

fn void try_next_gives_each_thing_in_the_order_of_registration() @test
{
    @with_ears(; ListenerRegistry{Ear}* ears)
    {
        test::eq(ears.try_next(0, ears.last_number)!!.name, "first");
        test::eq(ears.try_next(1, ears.last_number)!!.name, "second");
        test::eq(ears.try_next(2, ears.last_number)!!.name, "third");
        test::@error(ears.try_next(3, ears.last_number), NOT_FOUND);
    };
}

fn void try_next_goes_on_after_things_that_are_gone() @test
{
    @with_ears(; ListenerRegistry{Ear}* ears)
    {
        (void)ears.try_unregister({ .name = "first" })!!;
        (void)ears.try_unregister({ .name = "second" })!!;

        test::eq(ears.try_next(2, ears.last_number)!!.name, "third");
        test::eq(ears.try_next(1, ears.last_number)!!.name, "third");
    };
}

fn void try_next_finds_each_thing_in_a_list_with_gaps() @test
{
    @with_ears(; ListenerRegistry{Ear}* ears)
    {
        for (int i; i < 20; i++) ears.register({ .name = i % 3 ? "gone" : "kept" });
        while (@ok(ears.try_unregister({ .name = "gone" })));

        sz at;
        ulong number;
        while (try ear = ears.try_next(number, ears.last_number))
        {
            test::eq(ear.number, ears.items[at++].number);
            number = ear.number;
        }

        test::eq(at, 10); // The three first ones, and seven that stay.
    };
}

fn void try_next_does_not_give_a_thing_that_came_after_the_last_one() @test
{
    @with_ears(; ListenerRegistry{Ear}* ears)
    {
        ulong last = ears.last_number;

        ears.register({ .name = "late" });

        test::@error(ears.try_next(3, last), NOT_FOUND);
        test::eq(ears.try_next(3, ears.last_number)!!.name, "late");
    };
}

fn void a_thing_gets_no_number_of_one_that_is_gone() @test
{
    @with_ears(; ListenerRegistry{Ear}* ears)
    {
        (void)ears.try_unregister({ .name = "third" })!!;

        ears.register({ .name = "late", .number = 1 });

        test::eq(ears.items[2].number, 4UL);
    };
}

fn void try_unregister_gives_back_the_last_thing_that_is_the_same() @test
{
    @with_ears(; ListenerRegistry{Ear}* ears)
    {
        ears.register({ .name = "first", .size = 9 });

        Ear gone = ears.try_unregister({ .name = "first" })!!;

        test::eq(gone.size, 9);
        test::eq(ears.items.len(), 3);
        test::eq(ears.items[0].name, "first");
        test::@error(ears.try_unregister({ .name = "none" }), NOT_FOUND);
    };
}

// --- Private API ---

<*
 @param [&in] self
 @param [&in] other
*>
fn bool Ear.is_same(&self, Ear* other) => self.name == other.name;

<* Runs the body with three ears. The test stops if the registry keeps memory. *>
macro @with_ears(; @body(ListenerRegistry{Ear}* ears))
{
    ListenerRegistry{Ear} ears;
    ears.init(mem);
    defer ears.free();
    ears.register({ .name = "first" });
    ears.register({ .name = "second" });
    ears.register({ .name = "third" });
    @body(&ears);
}
