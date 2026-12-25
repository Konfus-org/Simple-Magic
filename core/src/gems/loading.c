/**
 * @file loading.c
 * @author Jeremy Hummel (konfusdev@gmail.com)
 * @brief Loading, binding and unloading gems. Implements magic/gems/loading.h.
 * @version 1.0
 * @date 2026-09-08
 * @copyright MagicGameEngine is Copyright (c) Jeremy Hummel
 */

#include "magic/gems/loading.h"
#include "magic/collections/string.h"
#include "magic/debug/asserts.h"
#include "magic/debug/logging.h"
#include "magic/gems/slots.h"
#include "magic/gems/state.h"
#include "magic/memory/alloc.h"
#include <stdio.h>
#include <string.h>

#if defined(MG_PLATFORM_WINDOWS)
    #include <windows.h>
#elif defined(MG_PLATFORM_IOS) || defined(MG_PLATFORM_LINUX)
    #include <dirent.h>
#else
    #error Platform not supported!
#endif

/* The platform's shared library extension: what marks a file in the gem
 * folder as a gem candidate. The hot-reload copies end in .tmp, so a scan for
 * this suffix never picks one up. */
#if defined(MG_PLATFORM_WINDOWS)
    #define MG_SHARED_LIB_EXT ".dll"
#elif defined(MG_PLATFORM_IOS)
    #define MG_SHARED_LIB_EXT ".dylib"
#elif defined(MG_PLATFORM_LINUX)
    #define MG_SHARED_LIB_EXT ".so"
#else
    #error Platform not supported!
#endif

/* A name as the MG_* format arguments want it: a view carries no terminator,
 * so every mention of one spells out the precision and the cast. Pairs with a
 * %.*s in the format. */
#define MG_VIEW_ARGS(view) (int)(view).count, (const char*)(view).items

/* The longest gem path the loader builds, on the stack: the folder, the file
 * and, under hot reload, the copy's suffix. Linux's PATH_MAX, and far past
 * Windows' MAX_PATH, so a path that does not fit could not have opened. */
#define MG_GEM_PATH_MAX 4096

#if defined(MG_HOT_RELOAD_GEMS)

/* Copies are numbered rather than reusing one name: the delete on unload can
 * fail (a debugger or virus scanner holding the file) and must not stop the
 * next load. The counter spans the process like the temp files it numbers,
 * so it is this module's own, not the app's. */
static u32 g_gem_generation = 0;

#endif // MG_HOT_RELOAD_GEMS

/**
 * @brief Points the engine's slots at what this gem provides.
 * Last loaded wins, with a warning on taking over another provider's slot; a
 * slot still holding its default is empty, not another provider's.
 */
static void mg_bind_gem(const mg_gem* gem) {
    const mg_gem_slot_table slots = mg_gem_slots();

    for (len i = 0; i < slots.count; i++) {
        const mg_gem_slot* slot = &slots.items[i];
        const mg_lib_fn provided = mg_find_symbol(&gem->lib, slot->name);
        if (provided == NULL) {
            continue;
        }

        if (*slot->ptr_address != NULL && *slot->ptr_address != slot->default_fn
            && *slot->ptr_address != provided) {
            MG_WARN(
                "Gem '%.*s' is taking over '%s' from another provider.",
                MG_VIEW_ARGS(gem->desc.name),
                slot->name);
        }
        *slot->ptr_address = provided;
    }

    /* The inverse walk: a published name no slot answers to is a forgotten
     * register line in a family's slots.c or a typo in the gem's fill table,
     * and either would otherwise fail silently. */
    for (len i = 0; i < gem->lib.symbols.count; i++) {
        const char* published = gem->lib.symbols.items[i].name;
        b8 matched = FALSE;
        for (len j = 0; j < slots.count && !matched; j++) {
            matched = strcmp(slots.items[j].name, published) == 0;
        }
        if (!matched) {
            MG_WARN(
                "Gem '%.*s' fills '%s', which no registered slot answers to.",
                MG_VIEW_ARGS(gem->desc.name),
                published);
        }
    }
}

/**
 * @brief Puts the slots this gem filled back to their defaults, before its
 * image goes away.
 */
static void mg_unbind_gem(const mg_gem* gem) {
    const mg_gem_slot_table slots = mg_gem_slots();

    for (len i = 0; i < slots.count; i++) {
        const mg_gem_slot* slot = &slots.items[i];
        if (*slot->ptr_address != NULL
            && mg_find_symbol(&gem->lib, slot->name) == *slot->ptr_address) {
            *slot->ptr_address = slot->default_fn;
        }
    }
}

/**
 * @brief Opens the library behind the gem, from a throwaway copy when hot
 * reload is compiled in.
 */
static b8 mg_open_gem_lib(mg_gem* gem, const char* path) {
#if defined(MG_HOT_RELOAD_GEMS)

    char copy[MG_GEM_PATH_MAX];
    const int written = snprintf(copy, sizeof(copy), "%s.%u.tmp", path, g_gem_generation);
    if (written < 0 || (size_t)written >= sizeof(copy)) {
        MG_ERROR("The path of gem '%s' is too long to copy for hot reload.", path);
        return FALSE;
    }
    g_gem_generation++;

    // mg_open_shared_lib keeps its own copy of the path; unload deletes that file.
    const b8 opened = mg_copy_shared_lib(path, copy) && mg_open_shared_lib(&gem->lib, copy);
    if (!opened) {
        remove(copy);
    }
    return opened;

#else

    return mg_open_shared_lib(&gem->lib, path);

#endif
}

/**
 * @brief Closes the image behind the gem and deletes the throwaway copy it was
 * opened from. Leaves the gem itself alone, which is what a reload needs.
 */
static void mg_close_gem_lib(mg_gem* gem) {
#if defined(MG_HOT_RELOAD_GEMS)
    /* Taken off the struct before the close frees it; deleted after, because
     * the file stays locked until the image is unmapped. */
    char* copy = gem->lib.path;
    gem->lib.path = NULL;

    mg_close_shared_lib(&gem->lib);

    if (copy != NULL) {
        remove(copy);
        mg_free(copy, MG_MEMORY_TAG_DYNAMIC_LIBRARY);
    }
#else
    mg_close_shared_lib(&gem->lib);
#endif
}

/**
 * @brief Reads the identity off an already-open image onto the gem: who it
 * is, what it needs and what it does. Nothing is bound and no hook fires, so
 * the dependencies a set is ordered by are readable before any gem is stood
 * up.
 * @return FALSE with the library still open; the caller decides whether that
 * means freeing a new gem or keeping an old one.
 */
static b8 mg_read_gem_desc(mg_gem* gem, const char* path) {
    // Cast through a named value; casting the call itself trips -Wbad-function-cast.
    const mg_lib_fn describe_export = mg_find_export(&gem->lib, MG_GEM_ENTRY_POINT);
    const mg_gem_describe_fn describe = (mg_gem_describe_fn)describe_export;
    const mg_gem_desc* desc = describe != NULL ? describe() : NULL;
    if (desc == NULL) {
        MG_ERROR("'%s' is not a gem: no %s export.", path, MG_GEM_ENTRY_POINT);
        return FALSE;
    }

    /* Checked before any other field is read: a different ABI is a different
     * layout, and every field sits at an offset that agreement decides. */
    if (desc->abi_version != MG_GEM_ABI_VERSION) {
        MG_ERROR(
            "Gem '%s' was built against gem ABI %u, this engine speaks %u.",
            path,
            desc->abi_version,
            MG_GEM_ABI_VERSION);
        return FALSE;
    }

    gem->desc = *desc;
    return TRUE;
}

/**
 * @brief Gives back everything a gem holds without firing a hook: its image,
 * its path and itself. The teardown for a gem whose on_load never ran, so it
 * has no on_unload owing; mg_unload_gem is the one for a gem that is up.
 */
static void mg_free_gem(mg_gem* gem) {
    mg_close_gem_lib(gem);
    mg_str_free(&gem->path);
    mg_free(gem, MG_MEMORY_TAG_DYNAMIC_LIBRARY);
}

/**
 * @brief Opens the gem at path and reads its identity, stopping short of
 * standing it up: nothing is bound and on_load has not fired. The half of a
 * load that answers who this is and what it needs.
 * @return The gem, unbound, or NULL on failure.
 */
static mg_gem* mg_open_gem(const char* path, mg_app* owner) {
    mg_gem* gem = mg_alloc_one(mg_gem, MG_MEMORY_TAG_DYNAMIC_LIBRARY);
    if (gem == NULL) {
        MG_ERROR("Out of memory loading gem '%s'.", path);
        return NULL;
    }

    gem->owner = owner;

    /* The path is copied, not borrowed: it has to outlive every reload. Any
     * failure from here frees the gem whole -- no hook has fired, so none is
     * owed, and freeing what never opened is a no-op. */
    gem->path = mg_str_new(mg_view_cstr(path));
    if (gem->path.items == NULL || !mg_open_gem_lib(gem, path) || !mg_read_gem_desc(gem, path)) {
        mg_free_gem(gem);
        return NULL;
    }

    return gem;
}

/**
 * @brief Stands an opened gem up: fills the slots it provides, then fires its
 * on_load. The other half of a load, split off so a set can be ordered
 * between the two -- a gem is only ever activated once everything it named
 * with MG_GEM_REQUIRES already has been.
 */
static void mg_activate_gem(mg_gem* gem) {
    mg_bind_gem(gem);

    if (gem->desc.hooks.on_load != NULL) {
        gem->desc.hooks.on_load(gem->owner);
    }

    MG_INFO(
        "Loaded gem '%.*s' %.*s by %.*s.",
        MG_VIEW_ARGS(gem->desc.name),
        MG_VIEW_ARGS(gem->desc.version),
        MG_VIEW_ARGS(gem->desc.author));
}

/**
 * @brief The gem in gems answering to name, or NULL when none does. Matching
 * is exact: a dependency names the gem the way that gem's own MG_PROVIDE_GEM
 * does.
 */
static const mg_gem* mg_gem_named(const mg_gem_list* gems, const mg_str_view name) {
    mg_gem_ptr* slot;
    mg_where(slot, gems, *slot != NULL) {
        if (mg_str_eq((*slot)->desc.name, name)) {
            return *slot;
        }
    }
    return NULL;
}

/** @brief Whether every gem this one requires is already standing in loaded. */
static b8 mg_gem_deps_met(const mg_gem* gem, const mg_gem_list* loaded) {
    for (len i = 0; i < gem->desc.dependency_count; i++) {
        if (mg_gem_named(loaded, gem->desc.dependencies[i]) == NULL) {
            return FALSE;
        }
    }
    return TRUE;
}

/**
 * @brief Opens the gem file named file inside folder and adds it to pool:
 * open and described, but unbound and with no hook fired.
 */
static void mg_pool_gem(mg_gem_list* pool, const char* folder, const char* file, mg_app* owner) {
    char path[MG_GEM_PATH_MAX];
    const int written = snprintf(path, sizeof(path), "%s/%s", folder, file);
    if (written < 0 || (size_t)written >= sizeof(path)) {
        MG_ERROR("Gem '%s' is not loaded: its path is too long.", file);
        return;
    }

    mg_gem* gem = mg_open_gem(path, owner);
    if (gem != NULL && !mg_gem_list_push(pool, gem)) {
        MG_ERROR("Out of memory pooling gem '%s'.", path);
        mg_free_gem(gem);
    }
}

mg_gem* mg_load_gem(const char* path, mg_app* owner) {
    MG_ASSERT_RETURN_VAL_IF(path != NULL, NULL, "path is null");

    mg_gem* gem = mg_open_gem(path, owner);
    if (gem == NULL) {
        return NULL;
    }

    /* Straight through: one gem loaded by name has no set to be ordered
     * against, so whatever it requires is the caller's to have loaded first. */
    mg_activate_gem(gem);
    return gem;
}

void mg_unload_gem(mg_gem* gem) {
    MG_ASSERT_RETURN_IF(gem != NULL, "Tried to unload a null gem");
    MG_INFO(
        "Unloading gem '%.*s' %.*s by %.*s.",
        MG_VIEW_ARGS(gem->desc.name),
        MG_VIEW_ARGS(gem->desc.version),
        MG_VIEW_ARGS(gem->desc.author));

    // First, while the image is still mapped and its slots are still bound.
    if (gem->desc.hooks.on_unload != NULL) {
        gem->desc.hooks.on_unload(gem->owner);
    }

    mg_unbind_gem(gem);
    mg_free_gem(gem);
}

void mg_reload_gem(mg_gem* gem) {
    MG_ASSERT_RETURN_IF(gem != NULL, "Tried to reload a null gem");

    /* Read before the close: gem->path is owned and survives the image, unlike
     * gem->desc.name, which is about to be unmapped. */
    const char* path = mg_str_to_cstr(gem->path);
    if (path == NULL) {
        MG_ERROR("Gem cannot be reloaded: it has no path to reload from.");
        return;
    }

    /* What the old image wants the new one to know: it serializes into this
     * before the close, the new image reads it back after the open. Owned here,
     * because the hooks that touch it belong to two different images. */
    mg_byte_list state = mg_byte_list_new(0);

    // The last thing the old image is asked to do, while it can still be asked.
    if (gem->desc.hooks.on_reload != NULL) {
        gem->desc.hooks.on_reload(gem->owner, state);
    }

    /* The desc's strings and hooks point into the image, so it is zeroed with
     * the close: a failed reopen must not call into an unmapped page. */
    mg_unbind_gem(gem);
    mg_close_gem_lib(gem);
    gem->desc = (mg_gem_desc) {0};

    if (!mg_open_gem_lib(gem, path)) {
        mg_byte_list_free(&state);
        MG_ERROR(
            "Gem '%s' did not reload and is now unloaded. Its slots are "
            "back to their defaults until a later reload finds the file.",
            path);
        return;
    }

    if (!mg_read_gem_desc(gem, path)) {
        mg_close_gem_lib(gem);
        mg_byte_list_free(&state);
        MG_ERROR("Gem '%s' reopened but did not attach, and is now unloaded.", path);
        return;
    }

    /* Bound, but no on_load: a reload is the same gem carrying on, and the
     * gems it stands on never went anywhere. mg_reload_gems keeps load order,
     * so by here each of those already has its own new image. */
    mg_bind_gem(gem);

    // Only once it is bound, so the hook finds its slots filled.
    if (gem->desc.hooks.on_reloaded != NULL) {
        gem->desc.hooks.on_reloaded(gem->owner, state);
    }
    mg_byte_list_free(&state);

    MG_INFO(
        "Reloaded gem '%.*s' %.*s by %.*s.",
        MG_VIEW_ARGS(gem->desc.name),
        MG_VIEW_ARGS(gem->desc.version),
        MG_VIEW_ARGS(gem->desc.author));
}

mg_gem_list mg_load_gems(const char* path, mg_app* owner) {
    mg_gem_list gems = mg_gem_list_construct();

    // An app with no gem folder is a legitimate configuration, not an error.
    if (path == NULL || *path == '\0') {
        return gems;
    }

    /* Step 1: open every gem file in the folder into the pool. Every
     * candidate is opened before any is stood up: what a gem requires is in
     * its desc, and a desc is only readable once its image is. The engine's
     * own scan, never the read_dir slot: gems are what fill the slots, so the
     * loader cannot ask a gem to find gems. One flat pass -- a gem is any
     * file ending in the platform's library extension, and subfolders are not
     * entered. */
    mg_gem_list pool = mg_gem_list_construct();

#if defined(MG_PLATFORM_WINDOWS)
    char pattern[MG_GEM_PATH_MAX];
    const int written = snprintf(pattern, sizeof(pattern), "%s/*" MG_SHARED_LIB_EXT, path);

    WIN32_FIND_DATAA found;
    const HANDLE find = written > 0 && (size_t)written < sizeof(pattern)
        ? FindFirstFileA(pattern, &found)
        : INVALID_HANDLE_VALUE;
    if (find == INVALID_HANDLE_VALUE) {
        MG_WARN("No gems found in '%s'.", path);
    } else {
        do {
            // A folder named like a library is not a gem.
            if ((found.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) == 0) {
                mg_pool_gem(&pool, path, found.cFileName, owner);
            }
        } while (FindNextFileA(find, &found) != 0);
        FindClose(find);
    }
#elif defined(MG_PLATFORM_IOS) || defined(MG_PLATFORM_LINUX)
    DIR* dir = opendir(path);
    if (dir == NULL) {
        MG_WARN("No gems found in '%s': the folder did not open.", path);
    } else {
        const struct dirent* entry;
        while ((entry = readdir(dir)) != NULL) {
            /* Kept only when the name ends in the extension; that also skips
             * the . and .. entries, which are too short to. */
            const char* name = entry->d_name;
            const size_t length = strlen(name);
            const size_t ext_length = sizeof(MG_SHARED_LIB_EXT) - 1;
            if (length > ext_length
                && strcmp(name + (length - ext_length), MG_SHARED_LIB_EXT) == 0) {
                mg_pool_gem(&pool, path, name, owner);
            }
        }
        closedir(dir);
    }
#endif

    /* Step 2: stand the pooled gems up in dependency order, moving each into
     * gems as it goes. Passes over the pool until one takes nothing: each
     * pass activates every gem whose dependencies are already standing, so a
     * chain comes up a link per pass. Quadratic in the gem count by
     * construction, over a list one folder scan bounds; the alternative is a
     * graph built to save microseconds once at load. */
    b8 took_one = TRUE;
    while (took_one) {
        took_one = FALSE;

        mg_gem_ptr* slot;
        mg_where(slot, &pool, *slot != NULL) {
            if (!mg_gem_deps_met(*slot, &gems)) {
                continue;
            }

            /* Out of the pool before it is stood up: on_load is the gem's
             * first chance to look around, and what it finds should not
             * include itself still waiting to be loaded. */
            mg_gem* gem = *slot;
            *slot = NULL;
            took_one = TRUE;

            mg_activate_gem(gem);
            if (!mg_gem_list_push(&gems, gem)) {
                MG_ERROR(
                    "Out of memory keeping gem '%.*s'; unloading it again.",
                    MG_VIEW_ARGS(gem->desc.name));
                mg_unload_gem(gem);
            }
        }
    }

    /* Step 3: whatever the passes could not take is reported, one line per
     * dependency it is still waiting on, and freed -- never stood up, so it
     * has no on_unload owing. A name another gem still in the pool answers to
     * is a cycle: that one is waiting too, or it would have gone first. A
     * name the pool has none of is a gem the folder simply does not hold. */
    mg_gem_ptr* left;
    mg_where(left, &pool, *left != NULL) {
        const mg_gem* gem = *left;
        for (len i = 0; i < gem->desc.dependency_count; i++) {
            const mg_str_view needed = gem->desc.dependencies[i];
            if (mg_gem_named(&gems, needed) != NULL) {
                continue;
            }
            MG_ERROR(
                "Gem '%.*s' is not loaded: it requires '%.*s', which %s.",
                MG_VIEW_ARGS(gem->desc.name),
                MG_VIEW_ARGS(needed),
                mg_gem_named(&pool, needed) != NULL ? "is itself waiting on a dependency cycle"
                                                    : "no gem in the folder provides");
        }
        mg_free_gem(*left);
        *left = NULL;
    }
    mg_gem_list_free(&pool);

    return gems;
}

void mg_unload_gems(mg_gem_list* gems) {
    MG_ASSERT_RETURN_IF(gems != NULL, "gems list is null");

    /* Back to front, the mirror of the order they were stood up in, so a gem
     * is torn down while every gem it depends on is still up and its
     * on_unload may still call into one. The list holds plain pointers with
     * no destructor behind them, so the unload is spelled out; an index walk
     * rather than mg_foreach, which only runs forwards, and counting down to
     * one rather than to zero, because len is unsigned. */
    for (len i = gems->count; i > 0; i--) {
        mg_gem_ptr* slot = mg_gem_list_at(gems, (ind)(i - 1));
        if (slot != NULL && *slot != NULL) {
            mg_unload_gem(*slot);
        }
    }
    mg_gem_list_free(gems);
}

void mg_reload_gems(mg_gem_list* gems) {
    MG_ASSERT_RETURN_IF(gems != NULL, "gems list is null");

    /* Forwards, which is load order: a gem's dependencies get their new
     * images before it gets its own. Skips the empty slot a failed load may
     * have left behind. */
    mg_gem_ptr* slot;
    mg_where(slot, gems, *slot != NULL) {
        mg_reload_gem(*slot);
    }
}
