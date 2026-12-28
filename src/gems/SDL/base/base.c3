<* A gem that starts SDL and sends the allocations and the log lines of SDL through the engine. *>
module sdl_base;
import sdl3, magic;

// --- Constants and faults ---

const usz USZ_MAX @private = ~(usz)0;

const usz SZ_MAX @private = USZ_MAX >> 1;

// The memory functions of SDL get no context, so the allocator cannot be in the state slot.
// This is the one module-level variable that the standards permit.
Allocator sdl_memory @private;

// --- Public API ---

<* @param [&out] desc *>
fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(
        desc,
        abi,
        "SDL_base",
        "1.0",
        "SDL brought up, allocating and logging through the engine",
        "Jeremy Hummel",
        hooks: { .on_load = &on_load, .on_unload = &on_unload },
        // SDL holds pointers into this library, and a quit of SDL closes the window.
        reload: WARM
    );
}

// --- Methods and internal helpers ---

module sdl_base @private;
import sdl3, magic;

<* @param [&inout] gem *>
fn void on_load(gems::Gem* gem)
{
    route_memory_to_magic(gem);
    sdl3::set_log_priorities(TRACE);
    sdl3::set_log_output_function(&write_to_magic_log, &gem.owner.log);
    // No subsystem flags, because each other SDL gem starts the subsystems that it uses.
    if (!sdl3::init(0))
    {
        gem.owner.log.error("SDL did not initialize: %s", sdl3::get_error());
    }
}

<* @param [&inout] gem *>
fn void on_unload(gems::Gem* gem)
{
    sdl3::quit();
    // After the quit, so that the log gets the lines that SDL writes during the quit.
    sdl3::set_log_output_function(sdl3::get_default_log_output_function(), null);
}

<* Gives a size from SDL as the allocator takes it: 1 byte or more, or 0 for a size that is too large. *>
fn sz block_size(usz size) => size > SZ_MAX ? 0 : (sz)(size ?: 1);

fn void* sdl_malloc(usz size)
{
    sz bytes = block_size(size);
    if (!bytes) return null;
    return sdl_memory.acquire(bytes, NO_ZERO) ?? null;
}

fn void* sdl_calloc(usz count, usz size)
{
    // Null when count * size does not fit, as calloc does.
    if (count && size > USZ_MAX / count) return null;
    sz bytes = block_size(count * size);
    if (!bytes) return null;
    return sdl_memory.acquire(bytes, ZERO) ?? null;
}

<* @param [inout] ptr *>
fn void* sdl_realloc(void* ptr, usz size)
{
    if (!ptr) return sdl_malloc(size);
    sz bytes = block_size(size);
    if (!bytes) return null;
    return sdl_memory.resize(ptr, bytes) ?? null;
}

<* @param [inout] ptr *>
fn void sdl_free(void* ptr) => sdl_memory.release(ptr, false);

<*
 Makes SDL allocate with the PLATFORM tag of the ledger of the gem.

 @param [&inout] gem
*>
fn void route_memory_to_magic(gems::Gem* gem)
{
    // A block that SDL already has must go back to the allocator that gave it.
    if (sdl3::get_num_allocations() > 0)
    {
        gem.owner.log.warn("SDL already holds allocations; leaving its allocator as it is.");
        return;
    }
    sdl_memory = gem.memory.allocator(PLATFORM);
    sdl3::set_memory_functions(&sdl_malloc, &sdl_calloc, &sdl_realloc, &sdl_free);
}

fn debug::Level level_from(LogPriority priority)
{
    switch (priority)
    {
        case TRACE:
        case VERBOSE:  return TRACE;
        case DEBUG:    return DEBUG;
        case WARN:     return WARN;
        case ERROR:    return ERROR;
        case CRITICAL: return FATAL;
        default:       return INFO;
    }
}

fn String category_name(LogCategory category)
{
    switch (category)
    {
        case APPLICATION: return "SDL/application";
        case ERROR:       return "SDL/error";
        case SYSTEM:      return "SDL/system";
        case AUDIO:       return "SDL/audio";
        case VIDEO:       return "SDL/video";
        case RENDER:      return "SDL/render";
        case INPUT:       return "SDL/input";
        case GPU:         return "SDL/gpu";
        default:          return "SDL";
    }
}

<* @param [&in] userdata : "the log of the app" *>
fn void write_to_magic_log(void* userdata, LogCategory category, LogPriority priority, ZString message)
{
    // A line from SDL has no file and line of the engine, so the line gets the ones of this function.
    ((debug::Log*)userdata).at(level_from(priority), $$FILE, $$LINE, "[%s] %s", category_name(category), message);
}
