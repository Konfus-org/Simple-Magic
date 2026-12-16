<*
 The QA app: runs the engine with whatever gems are in the gem folder,
 reports what it hears, and checks on exit that the loop ran, events arrived
 and the engine allocated through the allocator installed in on_init.
*>
module qa;
import std::io, std::os::env, magic;

usz events_heard;
usz starts;
usz updates;
usz fixed_updates;
Millis stats_timer;

<* An allocator that is the heap with a tally on the side. *>
struct CountingAllocator (Allocator)
{
	usz allocs;
	usz frees;
}

fn void*? CountingAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
	self.allocs++;
	return mem.acquire(size, init_type, alignment);
}

fn void*? CountingAllocator.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic
	=> mem.resize(ptr, new_size, alignment);

fn void CountingAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
	if (ptr) self.frees++;
	mem.release(ptr, aligned);
}

CountingAllocator counting;

fn void on_init()
{
	// The last moment this is allowed: nothing is allocated yet. A warm reload
	// comes through here again, with everything freed, so it is allowed then too.
	// Called outside the check: @check compiles away entirely in release builds.
	bool installed = memory::use_backing(&counting);
	log::@check(installed, "the QA allocator was refused");
	log::info("QA heard on_init (warm reloads so far: %d).", app::instance().warm_reloads);
}

fn void on_start()
{
	log::info("QA heard on_start.");
	starts++;
}

fn void on_event(void* sender, Event* evt)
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

fn void on_update(Millis dt)
{
	if (updates == 0) log::info("QA heard the first on_update, dt %f ms.", dt);
	updates++;
	stats_timer += dt;
	if (stats_timer >= 1000)
	{
		log::info("QA memory usage: %d bytes", memory::usage().total.live());
		stats_timer = 0;
	}
	if (reload_at && updates == reload_at) reload_gem("template");
	if (warm_reload_at && updates == warm_reload_at) warm_reload();
	if (exit_after && updates >= exit_after) events::queue(null, { .code = APP_REQUEST_EXIT });
}

fn void on_fixed_update(Millis fixed_dt) => fixed_updates++;

fn void on_exit()
{
	log::info("QA heard on_exit after %d updates, %d fixed updates and %d events.", updates, fixed_updates, events_heard);
	log::info("QA saw %d allocations and %d frees through its own allocator.", counting.allocs, counting.frees);
	log::@check(updates > 0, "the loop never reached on_update");
	log::@check(events_heard > 0, "the platform's events never reached on_event");
	log::@check(counting.allocs > 0, "the engine never allocated through the allocator on_init installed");
	if (warm_reload_at && updates > warm_reload_at)
	{
		log::@check(app::instance().warm_reloads == 1, "the warm reload never happened");
		log::@check(starts == 2, "the app did not start again after the warm reload");
	}
}

<* QA_FRAMES=n in the environment ends the run after n updates; for headless runs. *>
usz exit_after;
<* QA_RELOAD=n hot reloads the template gem on update n. *>
usz reload_at;
<*
 QA_WARM_RELOAD=n reloads SDL_base on update n, which only reloads warm; with
 no SDL_base loaded it asks for the warm reload directly.
*>
usz warm_reload_at;

fn void reload_gem(String name)
{
	foreach (gem : app::instance().gems)
	{
		if (gem.desc.name != name) continue;
		ReloadKind kind = gems::reload(gem);
		log::info("QA reloaded gem '%s': %s.", name, kind);
	}
}

fn void warm_reload()
{
	foreach (gem : app::instance().gems)
	{
		if (gem.desc.name != "SDL_base") continue;
		ReloadKind kind = gems::reload(gem);
		log::@check(kind == WARM, "SDL_base was not warm reloaded");
		return;
	}
	app::request_warm_reload(app::instance(), "QA_WARM_RELOAD asked for one");
}

fn int main(String[] args)
{
	if (try frames = env::tget_var("QA_FRAMES")) exit_after = frames.to_uint() ?? 0;
	if (try frame = env::tget_var("QA_RELOAD")) reload_at = frame.to_uint() ?? 0;
	if (try frame = env::tget_var("QA_WARM_RELOAD")) warm_reload_at = frame.to_uint() ?? 0;
	return app::run(args, {
		.on_init = &on_init,
		.on_start = &on_start,
		.on_event = &on_event,
		.on_update = &on_update,
		.on_fixed_update = &on_fixed_update,
		.on_exit = &on_exit,
	});
}
