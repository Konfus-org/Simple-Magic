<* The event registry: listeners, firing and the end-of-frame queue. *>
module magic::tests::events;
import std::collections::list, magic;

// --- Types ---

<* A listener that keeps what it hears. *>
struct Recorder
{
    List{events::Event} heard;
    events::Registry* requeue; // If set, queue APP_REQUEST_EXIT on hearing APP_INITIALIZED.
    List{String}* order; // If set, note `name` there on hearing anything.
    String name;
    bool handles; // Answer: handled.
}

// --- Public API ---

fn void a_method_can_be_a_hook() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.keep, WINDOW_RESIZED);

        registry.fire(null, { .code = WINDOW_RESIZED });

        test::eq(r.heard.len(), 1);
    };
}

fn void a_listener_hears_its_code() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record, WINDOW_RESIZED);

        registry.fire(null, { .code = WINDOW_RESIZED });

        test::eq(r.heard.len(), 1);
    };
}

fn void a_listener_does_not_hear_other_codes() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record, WINDOW_RESIZED);

        registry.fire(null, { .code = WINDOW_CLOSED });

        test::eq(r.heard.len(), 0);
    };
}

fn void a_listener_hears_the_payload() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record, WINDOW_RESIZED);

        registry.fire(null, { .code = WINDOW_RESIZED, .data.resize.size = { 640, 480 } });

        test::eq(r.heard[0].data.resize.size.width, 640u);
    };
}

fn void listeners_hear_in_registration_order() @test
{
    @with_registry(; events::Registry* registry)
    {
        List{String} order;
        defer order.free();
        Recorder first = { .order = &order, .name = "first" };
        Recorder second = { .order = &order, .name = "second" };
        defer first.free();
        defer second.free();
        registry.register(&first, &record, WINDOW_OPENED);
        registry.register(&second, &record, WINDOW_OPENED);

        registry.fire(null, { .code = WINDOW_OPENED });

        test::eq(order[0], "first");
        test::eq(order[1], "second");
    };
}

fn void a_handled_event_goes_no_further() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder first = { .handles = true };
        Recorder second;
        defer first.free();
        defer second.free();
        registry.register(&first, &record, INPUT_PRESSED);
        registry.register(&second, &record, INPUT_PRESSED);

        registry.fire(null, { .code = INPUT_PRESSED });

        test::eq(second.heard.len(), 0);
    };
}

fn void fire_answers_true_when_a_listener_handled_it() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r = { .handles = true };
        defer r.free();
        registry.register(&r, &record, INPUT_PRESSED);

        bool handled = registry.fire(null, { .code = INPUT_PRESSED });

        test::eq(handled, true);
    };
}

fn void fire_answers_false_when_no_listener_handled_it() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record, INPUT_PRESSED);

        bool handled = registry.fire(null, { .code = INPUT_PRESSED });

        test::eq(handled, false);
    };
}

fn void a_catch_all_listener_hears_every_code() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record);

        registry.fire(null, { .code = WINDOW_OPENED });
        registry.fire(null, { .code = INPUT_PRESSED });

        test::eq(r.heard.len(), 2);
    };
}

fn void a_catch_all_listener_hears_before_code_listeners() @test
{
    @with_registry(; events::Registry* registry)
    {
        List{String} order;
        defer order.free();
        Recorder specific = { .order = &order, .name = "specific" };
        Recorder any_code = { .order = &order, .name = "any" };
        defer specific.free();
        defer any_code.free();
        registry.register(&specific, &record, APP_QUITING);
        registry.register(&any_code, &record);

        registry.fire(null, { .code = APP_QUITING });

        test::eq(order[0], "any");
    };
}

fn void unregister_stops_a_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record, WINDOW_OPENED);
        registry.unregister(&r, &record, WINDOW_OPENED);

        registry.fire(null, { .code = WINDOW_OPENED });

        test::eq(r.heard.len(), 0);
    };
}

fn void unregister_leaves_other_listeners() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder a;
        Recorder b;
        defer a.free();
        defer b.free();
        registry.register(&a, &record, WINDOW_OPENED);
        registry.register(&b, &record, WINDOW_OPENED);
        registry.unregister(&a, &record, WINDOW_OPENED);

        registry.fire(null, { .code = WINDOW_OPENED });

        test::eq(b.heard.len(), 1);
    };
}

fn void unregister_to_one_code_keeps_the_catch_all_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record);
        registry.register(&r, &record, WINDOW_OPENED);
        registry.unregister(&r, &record, WINDOW_OPENED);

        registry.fire(null, { .code = WINDOW_CLOSED });

        test::eq(r.heard.len(), 1);
    };
}

fn void unregister_stops_a_catch_all_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record);
        registry.unregister(&r, &record);

        registry.fire(null, { .code = WINDOW_OPENED });

        test::eq(r.heard.len(), 0);
    };
}

fn void a_queued_event_waits_for_the_queue_to_be_processed() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record);

        registry.queue(null, { .code = WINDOW_OPENED });

        test::eq(r.heard.len(), 0);
    };
}

fn void processing_the_queue_delivers_in_queued_order() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record);
        registry.queue(null, { .code = WINDOW_OPENED });
        registry.queue(null, { .code = INPUT_PRESSED });

        registry.process_queue();

        test::eq(r.heard[0].code, events::Code.WINDOW_OPENED);
        test::eq(r.heard[1].code, events::Code.INPUT_PRESSED);
    };
}

fn void a_queued_event_keeps_its_own_copy_of_the_payload() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &record);
        events::Event resize = { .code = WINDOW_RESIZED, .data.resize.size = { 640, 480 } };
        registry.queue(null, resize);
        resize.data.resize.size = { 1, 1 };

        registry.process_queue();

        test::eq(r.heard[0].data.resize.size.width, 640u);
    };
}

fn void events_queued_while_processing_are_delivered_too() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r = { .requeue = registry };
        defer r.free();
        registry.register(&r, &record);
        registry.queue(null, { .code = APP_INITIALIZED });

        registry.process_queue();

        test::eq(r.heard.len(), 2);
        test::eq(r.heard[1].code, events::Code.APP_REQUEST_EXIT);
    };
}

fn void an_event_that_a_catch_all_listener_handles_goes_no_further() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder first = { .handles = true };
        defer first.free();
        Recorder second;
        defer second.free();
        registry.register(&first, &record);
        registry.register(&second, &record, WINDOW_RESIZED);

        test::eq(registry.fire(null, { .code = WINDOW_RESIZED }), true);

        test::eq(second.heard.len(), 0);
    };
}

fn void unregister_needs_the_listener_and_the_hook() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder first;
        defer first.free();
        Recorder second;
        defer second.free();
        registry.register(&first, &Recorder.keep, WINDOW_RESIZED);
        registry.register(&second, &record, WINDOW_RESIZED);

        registry.unregister(&second, &Recorder.keep, WINDOW_RESIZED);
        registry.fire(null, { .code = WINDOW_RESIZED });

        test::eq(first.heard.len(), 1);
        test::eq(second.heard.len(), 1);
    };
}

fn void each_list_gets_its_memory_from_the_allocator() @test
{
    memory::Ledger ledger;
    events::Registry registry;
    registry.init(ledger.allocator(EVENT));
    Recorder r;
    defer r.free();

    registry.register(&r, &record);
    sz each_event = ledger.usage_for(EVENT).live();
    registry.register(&r, &record, WINDOW_RESIZED);
    sz one_code = ledger.usage_for(EVENT).live();
    registry.queue(null, { .code = WINDOW_RESIZED });
    sz queued = ledger.usage_for(EVENT).live();
    registry.free();

    test::gt(each_event, 0);
    test::gt(one_code, each_event);
    test::gt(queued, one_code);
    test::eq(ledger.usage_for(EVENT).live(), 0);
}

// --- Private API ---

<* @param [&inout] self *>
fn void Recorder.free(&self) => self.heard.free();

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.keep(&self, void* sender, events::Event* evt) => record(self, sender, evt);

<*
 @param [&inout] r
 @param [in] sender
 @param [&in] evt
*>
fn bool record(Recorder* r, void* sender, events::Event* evt)
{
    r.heard.push(*evt);
    if (r.order) r.order.push(r.name);
    if (r.requeue && evt.code == APP_INITIALIZED)
    {
        r.requeue.queue(null, { .code = APP_REQUEST_EXIT });
    }
    return r.handles;
}

macro @with_registry(; @body(events::Registry* registry))
{
    events::Registry registry;
    registry.init(mem);
    defer registry.free();
    @body(&registry);
}
