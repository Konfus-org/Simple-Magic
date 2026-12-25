/**
 * @file file.c
 * @author Jeremy Hummel (konfusdev@gmail.com)
 * @brief File and directory operations. Implements magic/files/file.h and
 * magic/files/dirs.h.
 * @version 1.0
 * @date 2026-09-09
 * @copyright MagicGameEngine is Copyright (c) Jeremy Hummel
 */

#include "magic/files/file.h"
#include "magic/files/dirs.h"
#include "magic/platform/slots.h"

/* Thin wrappers over the platform slots: the slot is the implementation, and
 * its default answers when no gem fills it, so nothing here checks anything. */

mg_str mg_read_txt_file(const char* path) {
    return gs_platform_read_txt_file(path);
}

mg_byte_list mg_read_bin_file(const char* path) {
    return gs_platform_read_binary_file(path);
}

b8 mg_copy_file(const char* src_path, const char* dest_path) {
    return gs_platform_copy_file(src_path, dest_path);
}

b8 mg_delete_file(const char* path) {
    return gs_platform_delete_file(path);
}

b8 mg_file_exists(const char* path) {
    return gs_platform_file_exists(path);
}

b8 mg_dir_exists(const char* path) {
    return gs_platform_dir_exists(path);
}

mg_str_list mg_read_dir(const char* path, const char* filter) {
    mg_str_list names = gs_platform_read_dir(path);
    if (filter == NULL || *filter == '\0') {
        return names;
    }

    /* The filter is this layer's own, applied over what the slot hands back.
     * Walked back to front, so the swap remove never moves an entry the walk
     * has yet to judge. Dropped names are owned strings, freed as they go. */
    const mg_str_view pattern = mg_view_cstr(filter);
    for (len i = names.count; i > 0; i--) {
        mg_str* name = mg_str_list_at(&names, i - 1);
        if (!mg_str_contains(mg_view_str(*name), pattern)) {
            mg_str_free(name);
            mg_buffer_remove(&names, i - 1);
        }
    }
    return names;
}
