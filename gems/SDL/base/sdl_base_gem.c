/**
 * @file sdl_base_gem.c
 * @author Jeremy Hummel (konfusdev@gmail.com)
 * @brief The SDL base gem's identity: the one place SDL is brought up and put
 * back down, and where it is wired into the engine's memory and its log, top
 * to bottom in this one file: memory, logging, lifecycle, registration.
 *
 * Fills no slot. What this gem provides is a state, not a function: an SDL
 * initialized, allocating through mg_alloc and logging through MG_*, ready
 * for SDL_platform and SDL_gpu to open subsystems on. Both name it with
 * MG_GEM_REQUIRES, which is what puts this on_load ahead of theirs and this
 * on_unload behind them.
 * @version 1.0
 * @date 2026-09-11
 * @copyright MagicGameEngine is Copyright (c) Jeremy Hummel
 */

#include "magic/debug/asserts.h"
#include "magic/debug/logging.h"
#include "magic/gems/state.h"
#include "magic/memory/alloc.h"
#include <SDL3/SDL.h>

/* ========================================================================== */
/* Memory: SDL's own allocations routed UP into mg_alloc, tagged PLATFORM.    */
/* One direction only -- the engine's allocator is an app's to install and    */
/* defaults to libc, never to SDL -- so there is no cycle to break.           */
/* ========================================================================== */

/**
 * @brief SDL_malloc as the engine's malloc: routes into mg_alloc, so SDL's
 * internal allocations land on the tagged heap. SDL never passes a zero size.
 * size_t rather than len here and below: the signatures must match SDL's
 * SDL_malloc_func family exactly.
 * @param size How many bytes SDL asked for.
 * @return The allocation, or NULL on failure.
 */
static void* SDLCALL sdl_mg_malloc(const size_t size) {
    return mg_alloc(1, size > 0 ? size : 1, MG_MEMORY_TAG_PLATFORM);
}

/**
 * @brief SDL_calloc into mg_alloc, which already zeroes.
 * @param nmemb How many items SDL asked for.
 * @param size Bytes per item.
 * @return The zeroed allocation, or NULL on failure.
 */
static void* SDLCALL sdl_mg_calloc(const size_t nmemb, const size_t size) {
    return mg_alloc(nmemb > 0 ? nmemb : 1, size > 0 ? size : 1, MG_MEMORY_TAG_PLATFORM);
}

/**
 * @brief SDL_realloc into mg_resize, which keeps realloc semantics.
 * @param mem The block to resize; NULL allocates.
 * @param size The new byte count.
 * @return The possibly-moved block, or NULL on failure with mem untouched.
 */
static void* SDLCALL sdl_mg_realloc(void* mem, const size_t size) {
    return mg_resize(mem, 1, size > 0 ? size : 1, MG_MEMORY_TAG_PLATFORM);
}

/**
 * @brief SDL_free into mg_free. NULL is a no-op on both sides.
 * @param mem The block to release.
 */
static void SDLCALL sdl_mg_free(void* mem) {
    mg_free(mem, MG_MEMORY_TAG_PLATFORM);
}

/**
 * @brief Points SDL's allocator at the engine's, so SDL's internal usage
 * shows in the tag ledger. Only safe while SDL holds no allocations, so a
 * hot reload that left any live skips the redirect and keeps SDL on whatever
 * allocator those blocks came from.
 */
static void sdl_route_memory_to_magic(void) {
    if (SDL_GetNumAllocations() > 0) {
        MG_WARN("SDL already holds allocations; leaving its allocator as it is.");
        return;
    }
    SDL_SetMemoryFunctions(sdl_mg_malloc, sdl_mg_calloc, sdl_mg_realloc, sdl_mg_free);
}

/* ========================================================================== */
/* Logging: SDL's own log output routed UP into the engine's log. One         */
/* direction only -- nothing points a logger back at SDL_Log, which would be  */
/* a message going round forever.                                             */
/* ========================================================================== */

/**
 * @brief The engine severity an SDL priority means.
 * @param priority The priority SDL tagged the message with.
 * @return The level, INFO for a priority this SDL knows and this map does not.
 */
static mg_log_level sdl_level_from_priority(const SDL_LogPriority priority) {
    switch (priority) {
        case SDL_LOG_PRIORITY_TRACE:
        case SDL_LOG_PRIORITY_VERBOSE:
            return MG_LOG_LEVEL_TRACE;
        case SDL_LOG_PRIORITY_DEBUG:
            return MG_LOG_LEVEL_DEBUG;
        case SDL_LOG_PRIORITY_INFO:
            return MG_LOG_LEVEL_INFO;
        case SDL_LOG_PRIORITY_WARN:
            return MG_LOG_LEVEL_WARN;
        case SDL_LOG_PRIORITY_ERROR:
            return MG_LOG_LEVEL_ERROR;
        case SDL_LOG_PRIORITY_CRITICAL:
            return MG_LOG_LEVEL_FATAL;
        case SDL_LOG_PRIORITY_INVALID:
        case SDL_LOG_PRIORITY_COUNT:
        default:
            return MG_LOG_LEVEL_INFO;
    }
}

/**
 * @brief What SDL's category names, for the text of the line it tags.
 * Which part of SDL is talking is the one thing an SDL line carries that an
 * engine line does not, and the nearest thing it has to the file an engine
 * line names itself by.
 * @param category The category SDL tagged the message with.
 * @return A literal in this image, so it outlives the call.
 */
static const char* sdl_category_name(const int category) {
    switch (category) {
        case SDL_LOG_CATEGORY_APPLICATION:
            return "SDL/application";
        case SDL_LOG_CATEGORY_ERROR:
            return "SDL/error";
        case SDL_LOG_CATEGORY_SYSTEM:
            return "SDL/system";
        case SDL_LOG_CATEGORY_AUDIO:
            return "SDL/audio";
        case SDL_LOG_CATEGORY_VIDEO:
            return "SDL/video";
        case SDL_LOG_CATEGORY_RENDER:
            return "SDL/render";
        case SDL_LOG_CATEGORY_INPUT:
            return "SDL/input";
        case SDL_LOG_CATEGORY_GPU:
            return "SDL/gpu";
        default:
            return "SDL";
    }
}

/**
 * @brief SDL's log writer as a call into the engine's log.
 * @param userdata Unused; nothing rides along with the callback.
 * @param category The SDL category, which rides along in the line's text.
 * @param priority The SDL severity, mapped to an engine level.
 * @param message The line itself, already formatted by SDL.
 */
static void SDLCALL sdl_write_to_magic_log(
    void* userdata,
    const int category,
    const SDL_LogPriority priority,
    const char* message) {
    MG_UNUSED(userdata);

    /* This file and this line, which is the truth: an SDL line has no call
     * site this side of SDL, and here is where it enters the engine's log.
     * Not the category and line 0 -- a logger is free to read a zero line as
     * no source at all and drop the file with it, which is a category thrown
     * away and whatever punctuation its writer puts between the two left
     * standing on its own.
     *
     * So the category goes in the text, where nothing can drop it. "%s" and
     * not message for the same reason it is not the format anywhere else: the
     * line is already expanded, and a stray percent in it is a device name,
     * not a conversion to go reading arguments for. */
    mg_trace(
        sdl_level_from_priority(priority),
        __FILE__,
        __LINE__,
        "[%s] %s",
        sdl_category_name(category),
        message);
}

/**
 * @brief Points SDL's log at the engine's, so everything SDL says comes out
 * of MG_TRACE through MG_FATAL alongside the engine's own lines, under
 * whatever loggers the app registered. SDL is opened all the way up as it
 * goes: which severities are heard is the engine's call, made at compile time
 * in the MG_* macros, not SDL's to filter first.
 */
static void sdl_route_logging_to_magic(void) {
    SDL_SetLogPriorities(SDL_LOG_PRIORITY_TRACE);
    SDL_SetLogOutputFunction(sdl_write_to_magic_log, NULL);
}

/**
 * @brief Puts SDL's own log writer back, before this image goes away. The
 * callback sdl_route_logging_to_magic installed lives in this gem, so leaving
 * it in place past an unload leaves SDL calling into an unmapped page.
 */
static void sdl_restore_logging(void) {
    SDL_SetLogOutputFunction(SDL_GetDefaultLogOutputFunction(), NULL);
}

/* ========================================================================== */
/* Lifecycle                                                                  */
/* ========================================================================== */

/**
 * @brief Prepares the gem when the engine loads it: SDL's allocator first,
 * while SDL has yet to allocate anything for the redirect to orphan, then its
 * log, then SDL itself.
 * @param owner The app the gem was loaded into.
 */
static void sdl_base_on_load(mg_app* owner) {
    MG_UNUSED(owner);

    sdl_route_memory_to_magic();
    sdl_route_logging_to_magic();

    /* No subsystem flags: this gem brings the library up and nothing more.
     * Which subsystems run is for the gems built on it to say -- SDL_platform
     * asks for video and events, SDL_gpu for what it draws through -- and
     * SDL refcounts each, so every one of them is matched by its own quit. */
    if (!SDL_Init(0)) {
        MG_ERROR("SDL did not initialize: %s", SDL_GetError());
    }
}

/**
 * @brief Tears the gem down when the engine unloads it. Last of the SDL gems
 * to get here: the loader unloads back to front, so every gem that required
 * this one has already quit its subsystems.
 * @param owner The app the gem was loaded into.
 */
static void sdl_base_on_unload(mg_app* owner) {
    MG_UNUSED(owner);

    SDL_Quit();

    /* After the quit, so anything SDL says on its way out is still heard, and
     * before this image goes, so nothing SDL says afterwards calls into it. */
    sdl_restore_logging();
}

/* ========================================================================== */
/* Registration                                                               */
/* ========================================================================== */

MG_PROVIDE_GEM(
    "SDL_base",
    "1.0",
    "SDL brought up, allocating and logging through the engine",
    "Jeremy Hummel",
    MG_GEM_REQUIRES_NOTHING,
    sdl_base_on_load,
    NULL,
    NULL,
    sdl_base_on_unload)

/* No MG_GEM_FILL_SLOTS block: this gem fills no slot. */
