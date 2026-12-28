<* Tests of the clock: each method calls its entry of the `ClockApi`. *>
module magic::tests::platform;
import magic;

// --- Tests ---

fn void sleep_hands_on_how_long() @test
{
    @with_clock(; platform::Clock* clock, Machine* machine)
    {
        clock.sleep(5);

        test::eq(machine.calls.at(0), "sleep 5.000000");
    };
}

fn void timestamp_is_the_tables_clock() @test
{
    @with_clock(; platform::Clock* clock, Machine* machine)
    {
        machine.now = 125;

        chrono::Millis now = clock.timestamp();

        test::eq(now, 125.0);
    };
}

fn void datetime_is_the_tables_calendar() @test
{
    @with_clock(; platform::Clock* clock, Machine* machine)
    {
        chrono::DateTime now = clock.datetime();

        test::eq(now.year, 2024);
    };
}

// --- Methods and internal helpers ---

<* Run the body with a clock on a machine that holds `held`. *>
macro @with_clock(FakeLibrary[] held = {}; @body(platform::Clock* clock, Machine* machine))
{
    support::@with_machine(held; Machine* machine)
    {
        platform::Clock clock = { .api = support::CLOCK, .backend = machine };
        @body(&clock, machine);
    };
}
