module magic::tests::events;
import std::collections::list, magic;

struct Recorder
{
	List{EventCode} codes;
	bool handles;
	EventRegistry* registry; // For listeners that queue more events.
}

<* @param [&in] evt *>
fn bool record(void* listener, void* sender, Event* evt)
{
	Recorder* r = listener;
	r.codes.push(evt.code);
	return r.handles;
}

macro @with_registry(; @body(EventRegistry* registry))
{
	EventRegistry registry;
	registry.init();
	defer registry.free();
	@body(&registry);
}

fn void listeners_hear_their_code_only() @test
{
	@with_registry(; EventRegistry* registry)
	{
		Recorder r;
		defer r.codes.free();
		registry.listen(WINDOW_RESIZED, &r, &record);

		registry.fire(null, { .code = WINDOW_CLOSED });
		registry.fire(null, { .code = WINDOW_RESIZED });
		test::eq(r.codes.len(), 1);
		test::eq(r.codes[0], EventCode.WINDOW_RESIZED);
	};
}

fn void a_handled_event_stops_travelling() @test
{
	@with_registry(; EventRegistry* registry)
	{
		Recorder first = { .handles = true };
		Recorder second;
		defer first.codes.free();
		defer second.codes.free();
		registry.listen(INPUT_PRESSED, &first, &record);
		registry.listen(INPUT_PRESSED, &second, &record);

		test::eq(registry.fire(null, { .code = INPUT_PRESSED }), true);
		test::eq(first.codes.len(), 1);
		test::eq(second.codes.len(), 0);
	};
}

fn void catch_all_listeners_hear_first() @test
{
	@with_registry(; EventRegistry* registry)
	{
		Recorder any_code = { .handles = true };
		Recorder specific;
		defer any_code.codes.free();
		defer specific.codes.free();
		registry.listen(APP_QUITING, &specific, &record);
		registry.listen_any(&any_code, &record);

		registry.fire(null, { .code = APP_QUITING });
		test::eq(any_code.codes.len(), 1);
		test::eq(specific.codes.len(), 0);
	};
}

fn void unlisten_removes_exactly_that_registration() @test
{
	@with_registry(; EventRegistry* registry)
	{
		Recorder a;
		Recorder b;
		defer a.codes.free();
		defer b.codes.free();
		registry.listen(WINDOW_OPENED, &a, &record);
		registry.listen(WINDOW_OPENED, &b, &record);
		registry.unlisten(WINDOW_OPENED, &a, &record);

		registry.fire(null, { .code = WINDOW_OPENED });
		test::eq(a.codes.len(), 0);
		test::eq(b.codes.len(), 1);
	};
}

struct Payloads
{
	List{Event} seen;
}

<* @param [&in] evt *>
fn bool keep(void* listener, void* sender, Event* evt)
{
	((Payloads*)listener).seen.push(*evt);
	return false;
}

fn void queued_events_keep_their_payload_and_order() @test
{
	@with_registry(; EventRegistry* registry)
	{
		Payloads p;
		defer p.seen.free();
		registry.listen_any(&p, &keep);

		Event resize = { .code = WINDOW_RESIZED, .data.resize.size = { 640, 480 } };
		registry.queue(null, resize);
		resize.data.resize.size = { 1, 1 }; // The queue holds its own copy.
		registry.queue(null, { .code = INPUT_PRESSED, .data.press.key = SPACE });
		test::eq(p.seen.len(), 0);

		registry.process_queue();
		test::eq(p.seen.len(), 2);
		test::eq(p.seen[0].data.resize.size.width, 640u);
		test::eq(p.seen[1].data.press.key, KeyCode.SPACE);
	};
}

<* @param [&in] evt *>
fn bool requeue_once(void* listener, void* sender, Event* evt)
{
	Recorder* r = listener;
	if (evt.code == APP_INITIALIZED) r.registry.queue(null, { .code = APP_REQUEST_EXIT });
	return record(listener, sender, evt);
}

fn void processing_includes_events_queued_while_processing() @test
{
	@with_registry(; EventRegistry* registry)
	{
		Recorder r = { .registry = registry };
		defer r.codes.free();
		registry.listen_any(&r, &requeue_once);
		registry.queue(null, { .code = APP_INITIALIZED });
		registry.process_queue();
		test::eq(r.codes.len(), 2);
		test::eq(r.codes[1], EventCode.APP_REQUEST_EXIT);
	};
}
