<* Tests of the window: each method calls its entry of the `WindowApi`. *>
module magic::tests::platform;
import magic;

<* Run the body with a window on a machine that holds `held`. *>
macro @with_window(FakeLibrary[] held = {}; @body(platform::Window* window, Machine* machine))
{
    support::@with_machine(held; Machine* machine)
    {
        platform::Window window = { .api = support::WINDOW, .backend = machine };
        @body(&window, machine);
    };
}

fn void open_asks_the_table() @test
{
    @with_window(; platform::Window* window, Machine* machine)
    {
        window.open();

        test::eq(machine.calls.at(0), "open_window");
    };
}

fn void open_answers_what_the_table_answers() @test
{
    @with_window(; platform::Window* window, Machine* machine)
    {
        machine.refuses = true;

        bool up = window.open();

        test::eq(up, false);
    };
}

fn void close_asks_the_table() @test
{
    @with_window(; platform::Window* window, Machine* machine)
    {
        window.close();

        test::eq(machine.calls.at(0), "close_window");
    };
}

fn void apply_asks_the_table() @test
{
    @with_window(; platform::Window* window, Machine* machine)
    {
        window.apply();

        test::eq(machine.calls.at(0), "apply_window");
    };
}

fn void pump_answers_whether_the_window_is_still_there() @test
{
    @with_window(; platform::Window* window, Machine* machine)
    {
        machine.running = true;

        bool running = window.pump();

        test::eq(running, true);
    };
}

fn void poll_event_hands_out_the_event_of_the_window() @test
{
    @with_window(; platform::Window* window, Machine* machine)
    {
        machine.pending_events = 1;
        events::Event evt;

        window.poll_event(&evt);

        test::eq(evt.code, events::Code.WINDOW_OPENED);
    };
}

fn void poll_event_answers_false_once_there_are_no_more() @test
{
    @with_window(; platform::Window* window, Machine* machine)
    {
        events::Event evt;

        bool more = window.poll_event(&evt);

        test::eq(more, false);
    };
}
