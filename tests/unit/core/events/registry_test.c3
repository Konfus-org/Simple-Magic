<* The event registry: listeners, firing and the end-of-frame queue. *>
module magic::tests::events;
import std::collections::list, magic;

// --- Types ---

<* A listener that keeps what it hears. *>
struct Recorder
{
    List{magic::TypeId} heard; // The type of each event.
    uint width; // Of the last resize.
    events::Registry* requeue; // If set, queue an AppExitRequest on hearing a WindowMinimized.
    events::Registry* leaves; // `on_open_leave` unregisters itself and `early` from it, and registers `added`.
    Recorder* early;
    Recorder* added;
    List{String}* order; // If set, note `name` there on hearing anything.
    String name;
    bool handles; // Answer: handled.
}

<* An event that the engine does not know, as a gem has it. *>
struct Explosion
{
    uint size;
}

// --- Public API ---

fn void an_event_can_have_a_type_that_the_engine_does_not_know() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_explosion);

        registry.fire(null, (Explosion){ 7 });
        registry.fire(null, (events::WindowOpened){});

        test::eq(r.heard.len(), 1);
        test::eq(r.width, 7u);
    };
}

fn void try_as_gives_only_the_type_of_the_event() @test
{
    Explosion explosion = { 7 };
    events::Event event = { magic::type_id(Explosion), &explosion };

    test::eq((event.try_as(Explosion) ?? &&(Explosion){}).size, 7u);
    test::@error(event.try_as(events::WindowResize), NOT_FOUND);
}

fn void free_frees_an_event_that_did_not_fire() @test
{
    memory::Ledger ledger;
    events::Registry registry;
    registry.init(ledger.allocator(EVENT));
    registry.queue(null, (Explosion){ 7 });

    registry.free();

    test::eq(ledger.usage_for(EVENT).live(), 0);
}

fn void a_listener_hears_its_type() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_resize);

        registry.fire(null, (events::WindowResize){});

        test::eq(r.heard.len(), 1);
    };
}

fn void a_listener_does_not_hear_other_types() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_resize);

        registry.fire(null, (events::WindowClosed){});

        test::eq(r.heard.len(), 0);
    };
}

fn void a_listener_hears_the_payload() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_resize);

        registry.fire(null, (events::WindowResize){ { 640, 480 } });

        test::eq(r.width, 640u);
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
        registry.register(&first, &Recorder.on_open);
        registry.register(&second, &Recorder.on_open);

        registry.fire(null, (events::WindowOpened){});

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
        registry.register(&first, &Recorder.on_press);
        registry.register(&second, &Recorder.on_press);

        registry.fire(null, (events::InputPress){});

        test::eq(second.heard.len(), 0);
    };
}

fn void fire_answers_true_when_a_listener_handled_it() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r = { .handles = true };
        defer r.free();
        registry.register(&r, &Recorder.on_press);

        bool handled = registry.fire(null, (events::InputPress){});

        test::eq(handled, true);
    };
}

fn void fire_answers_false_when_no_listener_handled_it() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_press);

        bool handled = registry.fire(null, (events::InputPress){});

        test::eq(handled, false);
    };
}

fn void a_catch_all_listener_hears_every_type() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_any);

        registry.fire(null, (events::WindowOpened){});
        registry.fire(null, (events::InputPress){});

        test::eq(r.heard.len(), 2);
    };
}

fn void a_catch_all_listener_hears_before_the_listeners_of_one_type() @test
{
    @with_registry(; events::Registry* registry)
    {
        List{String} order;
        defer order.free();
        Recorder specific = { .order = &order, .name = "specific" };
        Recorder any_type = { .order = &order, .name = "any" };
        defer specific.free();
        defer any_type.free();
        registry.register(&specific, &Recorder.on_quit);
        registry.register(&any_type, &Recorder.on_any);

        registry.fire(null, (events::AppQuit){});

        test::eq(order[0], "any");
    };
}

fn void unregister_stops_a_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_open);
        registry.unregister(&r, &Recorder.on_open);

        registry.fire(null, (events::WindowOpened){});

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
        registry.register(&a, &Recorder.on_open);
        registry.register(&b, &Recorder.on_open);
        registry.unregister(&b, &Recorder.on_open);

        registry.fire(null, (events::WindowOpened){});

        test::eq(a.heard.len(), 1);
        test::eq(b.heard.len(), 0);
    };
}

fn void a_hook_can_unregister_itself_and_an_earlier_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder early;
        Recorder leaver = { .leaves = registry, .early = &early };
        Recorder late;
        defer early.free();
        defer leaver.free();
        defer late.free();
        registry.register(&early, &Recorder.on_resize);
        registry.register(&leaver, &Recorder.on_open_leave);
        registry.register(&late, &Recorder.on_open);

        registry.fire(null, (events::WindowOpened){});
        registry.fire(null, (events::WindowOpened){});
        registry.fire(null, (events::WindowResize){});

        test::eq(early.heard.len(), 0);
        test::eq(leaver.heard.len(), 1);
        test::eq(late.heard.len(), 2);
    };
}

fn void a_listener_that_a_hook_adds_gets_only_the_next_event() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder added;
        Recorder adder = { .leaves = registry, .added = &added };
        defer added.free();
        defer adder.free();
        registry.register(&adder, &Recorder.on_open_leave);

        registry.fire(null, (events::WindowOpened){});
        test::eq(added.heard.len(), 0);
        registry.fire(null, (events::WindowOpened){});

        test::eq(added.heard.len(), 1);
    };
}

<* The linker can give two hooks with the same code one address. *>
fn void unregister_keeps_the_same_hook_for_a_different_event() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        events::Registration opened = events::registration(&r, &Recorder.on_open);
        events::Registration closed = opened;
        closed.type = magic::type_id(events::WindowClosed);
        registry.add_listener(opened);

        registry.remove_listener(closed);
        registry.fire(null, (events::WindowOpened){});

        test::eq(r.heard.len(), 1);
    };
}

fn void unregister_of_one_type_keeps_the_catch_all_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_any);
        registry.register(&r, &Recorder.on_open);
        registry.unregister(&r, &Recorder.on_open);

        registry.fire(null, (events::WindowClosed){});

        test::eq(r.heard.len(), 1);
    };
}

fn void unregister_stops_a_catch_all_listener() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_any);
        registry.unregister(&r, &Recorder.on_any);

        registry.fire(null, (events::WindowOpened){});

        test::eq(r.heard.len(), 0);
    };
}

fn void a_queued_event_waits_for_the_queue_to_be_processed() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_any);

        registry.queue(null, (events::WindowOpened){});

        test::eq(r.heard.len(), 0);
    };
}

fn void processing_the_queue_delivers_in_queued_order() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_any);
        registry.queue(null, (events::WindowOpened){});
        registry.queue(null, (events::InputPress){});

        registry.process_queue();

        test::eq(r.heard[0], magic::type_id(events::WindowOpened));
        test::eq(r.heard[1], magic::type_id(events::InputPress));
    };
}

fn void a_queued_event_keeps_its_own_copy_of_the_payload() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r;
        defer r.free();
        registry.register(&r, &Recorder.on_any);
        events::WindowResize resize = { { 640, 480 } };
        registry.queue(null, resize);
        resize.size = { 1, 1 };

        registry.process_queue();

        test::eq(r.width, 640u);
    };
}

fn void events_queued_while_processing_are_delivered_too() @test
{
    @with_registry(; events::Registry* registry)
    {
        Recorder r = { .requeue = registry };
        defer r.free();
        registry.register(&r, &Recorder.on_any);
        registry.queue(null, (events::WindowMinimized){});

        registry.process_queue();

        test::eq(r.heard.len(), 2);
        test::eq(r.heard[1], magic::type_id(events::AppExitRequest));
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
        registry.register(&first, &Recorder.on_any);
        registry.register(&second, &Recorder.on_resize);

        test::eq(registry.fire(null, (events::WindowResize){}), true);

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
        registry.register(&first, &Recorder.on_resize);
        registry.register(&second, &Recorder.on_resize);

        registry.unregister(&second, &other_hook);
        registry.fire(null, (events::WindowResize){});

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

    registry.register(&r, &Recorder.on_any);
    sz listeners = ledger.usage_for(EVENT).live();
    registry.queue(null, (events::WindowResize){});
    sz queued = ledger.usage_for(EVENT).live();
    registry.free();

    test::gt(listeners, 0);
    test::gt(queued, listeners);
    test::eq(ledger.usage_for(EVENT).live(), 0);
}

// --- Private API ---

<* @param [&inout] self *>
fn void Recorder.free(&self)
{
    self.heard.free();
}

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.on_any(&self, void* sender, events::Event* evt)
{
    if (try resize = evt.try_as(events::WindowResize)) self.width = resize.size.width;
    if (self.requeue && @ok(evt.try_as(events::WindowMinimized))) self.requeue.queue(null, (events::AppExitRequest){});
    return self.keep(evt.type);
}

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.on_resize(&self, void* sender, events::WindowResize* evt)
{
    self.width = evt.size.width;
    return self.keep(magic::type_id(events::WindowResize));
}

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.on_open(&self, void* sender, events::WindowOpened* evt)
{
    return self.keep(magic::type_id(events::WindowOpened));
}

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.on_open_leave(&self, void* sender, events::WindowOpened* evt)
{
    if (self.early) self.leaves.unregister(self.early, &Recorder.on_resize);
    self.leaves.unregister(self, &Recorder.on_open_leave);
    if (self.added) self.leaves.register(self.added, &Recorder.on_open);
    return self.keep(magic::type_id(events::WindowOpened));
}

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.on_press(&self, void* sender, events::InputPress* evt)
{
    return self.keep(magic::type_id(events::InputPress));
}

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.on_quit(&self, void* sender, events::AppQuit* evt) => self.keep(magic::type_id(events::AppQuit));

<*
 @param [&inout] self
 @param [in] sender
 @param [&in] evt
*>
fn bool Recorder.on_explosion(&self, void* sender, Explosion* evt)
{
    self.width = evt.size;
    return self.keep(magic::type_id(Explosion));
}

<*
 @param [&inout] r
 @param [in] sender
 @param [&in] evt
*>
fn bool other_hook(Recorder* r, void* sender, events::WindowResize* evt)
{
    return r.keep(magic::type_id(events::WindowResize));
}

<* @param [&inout] self *>
fn bool Recorder.keep(&self, magic::TypeId type)
{
    self.heard.push(type);
    if (self.order) self.order.push(self.name);
    return self.handles;
}

macro @with_registry(; @body(events::Registry* registry))
{
    events::Registry registry;
    registry.init(mem);
    defer registry.free();
    @body(&registry);
}
