<*
 The QA app: runs the engine with whatever gems are in the gem folder until
 its window closes, reports what it hears, and checks on exit that the loop
 ran, events arrived and the engine allocated through the allocator installed
 in on_init. Automated checks are unit tests (tests/unit).
*>
module qa;
import std::io, magic;

usz events_heard;
usz updates;
usz fixed_updates;
Millis stats_timer;

<* An allocator that is the heap with a tally on the side. *>
struct CountingAllocator (Allocator)
{
	usz allocs;
	usz frees;
}

<* @param [&inout] self *>
fn void*? CountingAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
	self.allocs++;
	return mem.acquire(size, init_type, alignment);
}

fn void*? CountingAllocator.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic
	=> mem.resize(ptr, new_size, alignment);

<* @param [&inout] self *>
fn void CountingAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
	if (ptr) self.frees++;
	mem.release(ptr, aligned);
}

CountingAllocator counting;

<* @param [&inout] app *>
fn void on_init(App* app)
{
	// Allowed only while nothing is allocated: before the first allocation, and
	// again on a warm reload, which frees everything before it comes back here.
	// Called outside the check: @check compiles away entirely in release builds.
	bool installed = memory::current().use_backing(&counting);
	log::@check(installed, "the QA allocator was refused");
	log::info("QA heard on_init (warm reloads so far: %d).", app.warm_reloads);
}

<* @param [&inout] app *>
fn void on_start(App* app) => log::info("QA heard on_start.");

<*
 @param [&inout] app
 @param [&in] evt
*>
fn void on_event(App* app, void* sender, Event* evt)
{
	events_heard++;
	switch (evt.code)
	{
		case WINDOW_RESIZED:
			log::info("QA heard %s: %d x %d", evt.code, evt.data.resize.size.width, evt.data.resize.size.height);
		case INPUT_PRESSED:
		case INPUT_RELEASED:
			log::info("QA heard %s: key %s, button %s", evt.code, evt.data.press.key, evt.data.press.button);
		case INPUT_DEVICE_CONNECTED:
		case INPUT_DEVICE_DISCONNECTED:
			log::info("QA heard %s: %s", evt.code, evt.data.device.kind);
		case INPUT_MOUSE_MOVED:
			// Trace: the mouse fires many of these a frame.
			MouseMoveEvent move = evt.data.move;
			log::trace("QA heard %s: %.1f, %.1f (moved %.1f, %.1f)", evt.code, move.x, move.y, move.delta_x, move.delta_y);
		default:
			log::info("QA heard %s (%d)", evt.code, evt.code.ordinal);
	}
}

<* @param [&inout] app *>
fn void on_update(App* app, Millis dt)
{
	if (updates == 0) log::info("QA heard the first on_update, dt %f ms.", dt);
	updates++;
	stats_timer += dt;
	if (stats_timer >= 1000)
	{
		log::info("QA memory usage: %d bytes", memory::current().usage.total.live());
		stats_timer = 0;
	}
}

<* @param [&inout] app *>
fn void on_fixed_update(App* app, Millis fixed_dt) => fixed_updates++;

<* @param [&inout] app *>
fn void on_exit(App* app)
{
	log::info("QA heard on_exit after %d updates, %d fixed updates and %d events.", updates, fixed_updates, events_heard);
	log::info("QA saw %d allocations and %d frees through its own allocator.", counting.allocs, counting.frees);
	log::@check(updates > 0, "the loop never reached on_update");
	log::@check(events_heard > 0, "the platform's events never reached on_event");
	log::@check(counting.allocs > 0, "the engine never allocated through the allocator on_init installed");
}

fn int main(String[] args)
{
	App app;
	return app.run(args, {
		.on_init = &on_init,
		.on_start = &on_start,
		.on_event = &on_event,
		.on_update = &on_update,
		.on_fixed_update = &on_fixed_update,
		.on_exit = &on_exit,
	});
}
