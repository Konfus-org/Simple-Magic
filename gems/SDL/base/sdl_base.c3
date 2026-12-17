<*
 SDL brought up, allocating and logging through the engine. Fills no slot:
 the other SDL gems require this one.
*>
module sdl_base;
import magic, sdl3;

<* @param [&in] owner *>
fn void on_load(App* owner)
{
	route_memory_to_magic();
	route_logging_to_magic();
	// No subsystem flags: this gem brings the library up and nothing more.
	if (!sdl3::init(0)) log::error("SDL did not initialize: %s", sdl3::get_error());
}

<* @param [&in] owner *>
fn void on_unload(App* owner)
{
	sdl3::quit();
	// After the quit, so anything SDL says on its way out is still heard.
	sdl3::set_log_output_function(sdl3::get_default_log_output_function(), null);
}

fn void* describe() @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe("SDL_base", "1.0", "SDL brought up, allocating and logging through the engine", "Jeremy Hummel",
		hooks: { .on_load = &on_load, .on_unload = &on_unload },
		// SDL holds pointers into this image, and quitting it takes the window down.
		reload: WARM);
	return &desc;
}

module sdl_base @private;
import magic, sdl3;

// ---- Memory: SDL's allocations are booked under PLATFORM. ----

fn void* sdl_malloc(usz size) => memory::allocator(PLATFORM).acquire((sz)(size ?: 1), NO_ZERO) ?? null;
fn void* sdl_calloc(usz count, usz size) => memory::allocator(PLATFORM).acquire((sz)((count ?: 1) * (size ?: 1)), ZERO) ?? null;

fn void* sdl_realloc(void* ptr, usz size)
{
	if (!ptr) return sdl_malloc(size);
	return memory::allocator(PLATFORM).resize(ptr, (sz)(size ?: 1)) ?? null;
}

fn void sdl_free(void* ptr) => memory::allocator(PLATFORM).release(ptr, false);

fn void route_memory_to_magic()
{
	// Memory SDL already handed out would be freed through the wrong allocator.
	if (sdl3::get_num_allocations() > 0)
	{
		log::warn("SDL already holds allocations; leaving its allocator as it is.");
		return;
	}
	sdl3::set_memory_functions(&sdl_malloc, &sdl_calloc, &sdl_realloc, &sdl_free);
}

// ---- Logging: SDL's log lines go through the engine's log. ----

fn log::Level level_from(LogPriority priority)
{
	switch (priority)
	{
		case sdl3::LogPriority.TRACE:
		case sdl3::LogPriority.VERBOSE: return TRACE;
		case sdl3::LogPriority.DEBUG: return DEBUG;
		case sdl3::LogPriority.WARN: return WARN;
		case sdl3::LogPriority.ERROR: return ERROR;
		case sdl3::LogPriority.CRITICAL: return FATAL;
		default: return INFO;
	}
}

fn String category_name(CInt category)
{
	switch ((LogCategory)category)
	{
		case APPLICATION: return "SDL/application";
		case ERROR: return "SDL/error";
		case SYSTEM: return "SDL/system";
		case AUDIO: return "SDL/audio";
		case VIDEO: return "SDL/video";
		case RENDER: return "SDL/render";
		case INPUT: return "SDL/input";
		case GPU: return "SDL/gpu";
		default: return "SDL";
	}
}

fn void write_to_magic_log(void* userdata, CInt category, LogPriority priority, ZString message)
{
	// This file and line, which is the truth: an SDL line has no call site of ours.
	log::at(level_from(priority), $$FILE, $$LINE, "[%s] %s", category_name(category), message);
}

fn void route_logging_to_magic()
{
	sdl3::set_log_priorities(TRACE);
	sdl3::set_log_output_function(&write_to_magic_log, null);
}
