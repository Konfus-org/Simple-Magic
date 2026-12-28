<* The event registry: listeners, firing and the end-of-frame queue. *>
module magic::tests::events;
import std::collections::list, magic;

<* A listener that keeps what it hears. *>
struct Recorder
{
    List{events::Event} heard;
    bool handles; // Answer: handled.
    events::Registry* requeue; // If set, queue APP_REQUEST_EXIT on hearing APP_INITIALIZED.
    List{String}* order; // If set, note `name` there on hearing anything.
    String name;
}

<* @param [&inout] self *>
fn void Recorder.free(&self) => self.heard.free();

<*
 @param [&inout] listener : "a Recorder"
 @param [in] sender
 @param [&in] evt
*>
fn bool record(void* listener, void* sender, events::Event* evt)
{
    Recorder* r = listener;
    r.heard.push(*evt);
    if (r.order) r.order.push(r.name);
    if (r.requeue && evt.code == APP_INITIALIZED) r.requeue.queue(null, { .code = APP_REQUEST_EXIT });
    return r.handles;
}

macro @with_registry(; @body(events::Registry* registry))
{
    events::Registry registry;
    registry.init(mem);
    defer registry.free();
    @body(&registry);
}

fn void a_listener_hears_its_code() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.listen(&r, &record, WINDOW_RESIZED);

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
        registry.listen(&r, &record, WINDOW_RESIZED);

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
        registry.listen(&r, &record, WINDOW_RESIZED);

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
        registry.listen(&first, &record, WINDOW_OPENED);
        registry.listen(&second, &record, WINDOW_OPENED);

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
        registry.listen(&first, &record, INPUT_PRESSED);
        registry.listen(&second, &record, INPUT_PRESSED);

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
        registry.listen(&r, &record, INPUT_PRESSED);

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
        registry.listen(&r, &record, INPUT_PRESSED);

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
        registry.listen(&r, &record);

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
        registry.listen(&specific, &record, APP_QUITING);
        registry.listen(&any_code, &record);

        registry.fire(null, { .code = APP_QUITING });

        test::eq(order[0], "any");
    };
}

fn void stop_listening_stops_a_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.listen(&r, &record, WINDOW_OPENED);
        registry.stop_listening(&r, &record, WINDOW_OPENED);

        registry.fire(null, { .code = WINDOW_OPENED });

        test::eq(r.heard.len(), 0);
    };
}

fn void stop_listening_leaves_other_listeners() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder a;
        Recorder b;
        defer a.free();
        defer b.free();
        registry.listen(&a, &record, WINDOW_OPENED);
        registry.listen(&b, &record, WINDOW_OPENED);
        registry.stop_listening(&a, &record, WINDOW_OPENED);

        registry.fire(null, { .code = WINDOW_OPENED });

        test::eq(b.heard.len(), 1);
    };
}

fn void stop_listening_to_one_code_keeps_the_catch_all_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.listen(&r, &record);
        registry.listen(&r, &record, WINDOW_OPENED);
        registry.stop_listening(&r, &record, WINDOW_OPENED);

        registry.fire(null, { .code = WINDOW_CLOSED });

        test::eq(r.heard.len(), 1);
    };
}

fn void stop_listening_stops_a_catch_all_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.listen(&r, &record);
        registry.stop_listening(&r, &record);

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
        registry.listen(&r, &record);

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
        registry.listen(&r, &record);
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
        registry.listen(&r, &record);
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
        registry.listen(&r, &record);
        registry.queue(null, { .code = APP_INITIALIZED });

        registry.process_queue();

        test::eq(r.heard.len(), 2);
        test::eq(r.heard[1].code, events::Code.APP_REQUEST_EXIT);
    };
}

<*
 A listener like `record`, but outside the gem's library.

 @param [&inout] listener : "a Recorder"
 @param [in] sender
 @param [&in] evt
*>
fn bool record_outside(void* listener, void* sender, events::Event* evt) => record(listener, sender, evt);

<* Run the body with libraries that tell `record` as lying in a gem's library, and `record_outside` in none. *>
macro @with_gem_holding_record(; @body(platform::Libraries* libraries, void* library))
{
    support::@with_machine({ { .file = "gem.so", .code = &record } }; Machine* machine)
    {
        platform::Libraries libraries = { .api = support::LIBRARIES, .backend = machine };
        @body(&libraries, machine.library("gem.so"));
    };
}

fn void forgetting_its_library_unhooks_a_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        @with_gem_holding_record(; platform::Libraries* libraries, void* library)
        {
            Recorder r;
            defer r.free();
            registry.listen(&r, &record, WINDOW_OPENED);

            registry.forget_library(libraries, library);
            registry.fire(null, { .code = WINDOW_OPENED });

            test::eq(r.heard.len(), 0);
        };
    };
}

fn void forgetting_its_library_unhooks_a_catch_all_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        @with_gem_holding_record(; platform::Libraries* libraries, void* library)
        {
            Recorder r;
            defer r.free();
            registry.listen(&r, &record);

            registry.forget_library(libraries, library);
            registry.fire(null, { .code = WINDOW_OPENED });

            test::eq(r.heard.len(), 0);
        };
    };
}

fn void forgetting_a_library_keeps_the_listeners_outside_it() @test
{
    @with_registry(; events::Registry* registry)
    {
        @with_gem_holding_record(; platform::Libraries* libraries, void* library)
        {
            Recorder r;
            defer r.free();
            registry.listen(&r, &record_outside, WINDOW_OPENED);

            registry.forget_library(libraries, library);
            registry.fire(null, { .code = WINDOW_OPENED });

            test::eq(r.heard.len(), 1);
        };
    };
}

fn void forget_library_answers_how_many_listeners_it_dropped() @test
{
    @with_registry(; events::Registry* registry)
    {
        @with_gem_holding_record(; platform::Libraries* libraries, void* library)
        {
            Recorder r;
            defer r.free();
            registry.listen(&r, &record, WINDOW_OPENED);
            registry.listen(&r, &record_outside, WINDOW_CLOSED);
            registry.listen(&r, &record);

            sz dropped = registry.forget_library(libraries, library);

            test::eq(dropped, 2);
        };
    };
}
