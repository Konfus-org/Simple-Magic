/**
 * @file alloc.c
 * @author Jeremy Hummel (konfusdev@gmail.com)
 * @brief The one heap everything Magic owns is allocated from: the allocator
 * underneath, the per-tag ledger, and mg_alloc/mg_resize/mg_free on top.
 * Implements magic/memory/alloc.h, allocator.h and stats.h.
 * @version 1.0
 * @date 2026-09-08
 * @copyright MagicGameEngine is Copyright (c) Jeremy Hummel
 */

#include "magic/memory/alloc.h"
#include "magic/debug/asserts.h"
#include "magic/debug/logging.h"
#include "magic/memory/allocator.h"
#include <stddef.h>
#include <stdlib.h>

/* The gate the ledger and its header ride on. Always defined, never left to
 * the preprocessor's implicit 0, because -Wundef is an error here. */
#ifndef MG_TRACK_MEMORY
    #define MG_TRACK_MEMORY 0
#endif

#if MG_TRACK_MEMORY

/**
 * @brief The bookkeeping in front of every allocation: the payload's byte
 * count, which free and resize read back so the stats can count what the
 * public API never passes them. The union pads the header to full alignment,
 * so the payload right after it is as aligned as the allocator's own return
 * was.
 *
 * Here only while tracking is: it exists to answer "how many bytes is this
 * block" for a free that was told nothing, and with no books to keep there is
 * nothing to answer. A build without tracking hands the allocator's own
 * pointer straight back.
 */
typedef union mg_alloc_header {
    len size; /**< Payload bytes, the header not included. */

    /* Never read. The widest fundamental types, so the payload right past the
     * header is aligned for any of them. C11 says this in one word --
     * max_align_t -- which MSVC declares only in C++, so the types are named
     * instead. Naming them also tracks each ABI's own answer: 16 bytes where
     * long double needs it, 8 where it does not. */
    long long align_integer;
    long double align_float;
    void* align_pointer;
    void (*align_function)(void);
} mg_alloc_header;

    /** @brief What the payload sits behind; zero when nothing is tracked. */
    #define MG_ALLOC_OVERHEAD sizeof(mg_alloc_header)

#else

    #define MG_ALLOC_OVERHEAD 0u

#endif // MG_TRACK_MEMORY

/* The default allocator: libc's. alloc is calloc and not malloc because
 * zeroed is the contract, and calloc is the one call that keeps it. */
static void* mg_libc_alloc(const len size) {
    return calloc(1, (size_t)size);
}

static void* mg_libc_resize(void* ptr, const len new_size) {
    return realloc(ptr, (size_t)new_size);
}

static void mg_libc_free(void* ptr) {
    free(ptr);
}

static const mg_allocator g_libc_allocator = {mg_libc_alloc, mg_libc_resize, mg_libc_free};

/** @brief The allocator in use. Process-wide: a block outlives any one app. */
static const mg_allocator* g_allocator = &g_libc_allocator;

/** @brief Set by the first block handed out; closes the door on mg_use_allocator. */
static b8 g_has_allocated = FALSE;

/** @brief The ledger: bytes in and out, per tag and in total. Reads zero untracked. */
static mg_memory_usage g_usage;

void mg_use_allocator(const mg_allocator* allocator) {
    MG_ASSERT_RETURN_IF(
        !g_has_allocated,
        "an allocator can only be installed before the first allocation: blocks "
        "already handed out would go back to the wrong free. mg_on_init is the "
        "last moment that is still true.");
    MG_ASSERT_RETURN_IF(
        allocator == NULL
            || (allocator->alloc != NULL && allocator->resize != NULL && allocator->free != NULL),
        "an allocator needs all three of alloc, resize and free");

    g_allocator = allocator != NULL ? allocator : &g_libc_allocator;
}

const mg_allocator* mg_get_allocator(void) {
    return g_allocator;
}

mg_memory_usage mg_get_mem_usage(void) {
    return g_usage;
}

mg_memory_stats mg_get_mem_usage_for(const enum mg_memory_tag tag) {
    const mg_memory_stats empty = {.allocated = 0, .deallocated = 0};
    MG_ASSERT_RETURN_VAL_IF((len)tag < MG_MEMORY_TAG_COUNT, empty, "tag out of range");
    return g_usage.tagged[tag];
}

#if MG_TRACK_MEMORY
/** @brief Books new_bytes in and old_bytes out under tag: an alloc, a free, or both. */
static void mg_track(const len old_bytes, const len new_bytes, const enum mg_memory_tag tag) {
    MG_ASSERT_RETURN_IF((len)tag < MG_MEMORY_TAG_COUNT, "tag out of range");
    if (tag == MG_MEMORY_TAG_UNKNOWN) {
        MG_WARN("Given unknown memory tag to track! Memory should be properly tagged!");
    }

    g_usage.tagged[tag].allocated += new_bytes;
    g_usage.tagged[tag].deallocated += old_bytes;
    g_usage.total.allocated += new_bytes;
    g_usage.total.deallocated += old_bytes;
}
#endif

/**
 * @brief Whether count items of size bytes can be asked for at all, the
 * hidden header included. A cast-and-back round trip rather than a compare
 * against SIZE_MAX, which on a 64-bit target is tautological and an error
 * under -Werror.
 */
static b8 mg_fits_allocation(const len count, const len size) {
    const size_t narrow_count = (size_t)count;
    const size_t narrow_size = (size_t)size;

    if ((len)narrow_count != count || (len)narrow_size != size) {
        return FALSE;
    }

    /* size is never zero at either call site -- both reject it first -- but the
     * division has to be guarded where it is written, not where it is called. */
    if (narrow_size == 0) {
        return FALSE;
    }

    return narrow_count <= (SIZE_MAX - MG_ALLOC_OVERHEAD) / narrow_size;
}

void* mg_alloc(const len count, const len size, enum mg_memory_tag tag) {
    MG_ASSERT_RETURN_VAL_IF(count > 0, NULL, "count must not be zero");
    MG_ASSERT_RETURN_VAL_IF(size > 0, NULL, "size must not be zero");

    if (!mg_fits_allocation(count, size)) {
        MG_ERROR(
            "Refusing an allocation of %llu x %llu bytes: the size does not fit a size_t.",
            (unsigned long long)count,
            (unsigned long long)size);
        return NULL;
    }

    const len bytes = count * size;

    /* Through the allocator, so an app can put its own underneath the engine.
     * The zeroing alloc.h promises is the allocator's own contract, kept in
     * one call by the calloc default. */
    void* block = g_allocator->alloc(MG_ALLOC_OVERHEAD + bytes);
    if (block == NULL) {
        MG_ERROR(
            "Out of memory: %llu x %llu bytes.",
            (unsigned long long)count,
            (unsigned long long)size);
        return NULL;
    }

    /* Only now: a refused allocation is not a block, and must not be what
     * closes the door on mg_use_allocator. */
    g_has_allocated = TRUE;

#if MG_TRACK_MEMORY
    /* Tracked only once the allocation exists; a refusal is not usage. */
    mg_track(0, bytes, tag);

    // The caller's pointer is the first byte past the header.
    mg_alloc_header* header = block;
    header->size = bytes;
    return header + 1;
#else
    MG_UNUSED(tag);
    return block;
#endif
}

void* mg_resize(void* ptr, const len count, const len item_size, enum mg_memory_tag tag) {
    MG_ASSERT_RETURN_VAL_IF(count > 0, NULL, "count must not be zero");
    MG_ASSERT_RETURN_VAL_IF(item_size > 0, NULL, "item_size must not be zero");

    if (!mg_fits_allocation(count, item_size)) {
        MG_ERROR(
            "Refusing a resize to %llu x %llu bytes: the size does not fit a size_t.",
            (unsigned long long)count,
            (unsigned long long)item_size);
        return NULL;
    }

    const len new_bytes = count * item_size;

#if MG_TRACK_MEMORY
    /* A NULL ptr has no header in front of it, and its old length is 0 -- the
     * realloc semantics the allocator keeps make that a plain allocation. */
    mg_alloc_header* header = ptr != NULL ? (mg_alloc_header*)ptr - 1 : NULL;
    const len old_bytes = header != NULL ? header->size : 0;
    void* old_block = header;
#else
    void* old_block = ptr;
#endif

    /* Through the allocator's resize, which keeps realloc semantics: resizing
     * NULL allocates, and on failure the old block is untouched and still the
     * caller's to free, so the result must not go straight back over ptr. */
    void* resized = g_allocator->resize(old_block, MG_ALLOC_OVERHEAD + new_bytes);
    if (resized == NULL) {
        MG_ERROR(
            "Out of memory resizing to %llu x %llu bytes. The old allocation is untouched.",
            (unsigned long long)count,
            (unsigned long long)item_size);
        return NULL;
    }

    g_has_allocated = TRUE;

#if MG_TRACK_MEMORY
    mg_track(old_bytes, new_bytes, tag);

    /* Bytes past the old length are not zeroed: the allocator keeps realloc
     * semantics, and zeroing here would need a length it moved without. */
    mg_alloc_header* moved = resized;
    moved->size = new_bytes;
    return moved + 1;
#else
    MG_UNUSED(tag);
    return resized;
#endif
}

void mg_free(void* ptr, enum mg_memory_tag tag) {
    /* NULL stays a no-op, as free(NULL) is -- and it has no header to read. */
    if (ptr == NULL) {
        return;
    }

#if MG_TRACK_MEMORY
    /* What goes back to the allocator is what came from it: the header's
     * address, not the caller's. */
    mg_alloc_header* header = (mg_alloc_header*)ptr - 1;
    mg_track(header->size, 0, tag);
    g_allocator->free(header);
#else
    MG_UNUSED(tag);
    g_allocator->free(ptr);
#endif
}
