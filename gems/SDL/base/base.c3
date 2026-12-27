<*
 SDL brought up, allocating and logging through the engine. Implements no Api:
 the other SDL gems require this one.
*>
module sdl_base;
import magic, sdl3;

// ---- Memory: SDL's allocations are booked under PLATFORM. ----

// SDL's memory functions are handed no context of ours, so what they allocate
// from has to sit where they can find it: the one thing this gem keeps itself.
Allocator sdl_memory;

const usz USZ_MAX @private = ~(usz)0;

const usz SZ_MAX @private = USZ_MAX >> 1;

<* @param [&inout] owner *>
fn void on_load(App* owner, void** state)
{
    route_memory_to_magic(owner);
    sdl3::set_log_priorities(TRACE);
    sdl3::set_log_output_function(&write_to_magic_log, &owner.log);
    // No subsystem flags: this gem brings the library up and nothing more.
    if (!sdl3::init(0)) owner.log.error("SDL did not initialize: %s", sdl3::get_error());
}

<* @param [&in] owner *>
fn void on_unload(App* owner, void** state)
{
    sdl3::quit();
    // After the quit, so anything SDL says on its way out is still heard.
    sdl3::set_log_output_function(sdl3::get_default_log_output_function(), null);
}

fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(desc, abi, "SDL_base", "1.0",
        "SDL brought up, allocating and logging through the engine", "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        // SDL holds pointers into this library, and quitting it takes the window down.
        reload: WARM);
}

module sdl_base @private;
import magic, sdl3;

<* A size SDL asks for, as the allocator takes it: at least a byte, and refused (0) past the largest sz. *>
fn sz block_size(usz size) => size > SZ_MAX ? 0 : (sz)(size ?: 1);

fn void* sdl_malloc(usz size)
{
    sz bytes = block_size(size);
    if (!bytes) return null;
    return sdl_memory.acquire(bytes, NO_ZERO) ?? null;
}

<* Null, like calloc, when count * size does not fit. *>
fn void* sdl_calloc(usz count, usz size)
{
    if (count && size > USZ_MAX / count) return null;
    sz bytes = block_size(count * size);
    if (!bytes) return null;
    return sdl_memory.acquire(bytes, ZERO) ?? null;
}

fn void* sdl_realloc(void* ptr, usz size)
{
    if (!ptr) return sdl_malloc(size);
    sz bytes = block_size(size);
    if (!bytes) return null;
    return sdl_memory.resize(ptr, bytes) ?? null;
}

fn void sdl_free(void* ptr) => sdl_memory.release(ptr, false);

<* @param [&inout] owner *>
fn void route_memory_to_magic(App* owner)
{
    // Memory SDL already handed out would be freed through the wrong allocator.
    if (sdl3::get_num_allocations() > 0)
    {
        owner.log.warn("SDL already holds allocations; leaving its allocator as it is.");
        return;
    }
    sdl_memory = owner.memory.allocator(PLATFORM);
    sdl3::set_memory_functions(&sdl_malloc, &sdl_calloc, &sdl_realloc, &sdl_free);
}

// ---- Logging: SDL's log lines go through the engine's log. ----

fn log::Level level_from(LogPriority priority)
{
    switch (priority)
    {
        case TRACE:
        case VERBOSE: return TRACE;
        case DEBUG: return DEBUG;
        case WARN: return WARN;
        case ERROR: return ERROR;
        case CRITICAL: return FATAL;
        default: return INFO;
    }
}

fn String category_name(LogCategory category)
{
    switch (category)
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

<* @param [&in] userdata : "the app's log" *>
fn void write_to_magic_log(void* userdata, LogCategory category, LogPriority priority, ZString message)
{
    // This file and line, which is the truth: an SDL line has no call site of ours.
    ((Log*)userdata).at(level_from(priority), $$FILE, $$LINE, "[%s] %s", category_name(category), message);
}
