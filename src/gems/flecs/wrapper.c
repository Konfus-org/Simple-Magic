// The functions of flecs that the gem uses, with no struct of flecs in them. The structs are large and change with
// each version, so C3 does not copy them. bindings.c3 has the declarations for C3.
#include "flecs.h"

#include <stdio.h>

#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif

typedef struct Cursor {
    ecs_query_t *query;
    ecs_iter_t iter;
    struct Cursor *next_free;
} Cursor;

typedef struct {
    ecs_world_t *flecs;
    int32_t open_queries;
    Cursor *free_cursors; // A program opens the same queries in each frame, so a closed cursor stays for the next one.
    ecs_entity_t mismatch; // The tag of a component whose layout is reported.
} World;

// Sends the memory and the log of flecs to the engine. Call it before each other function.
EXPORT void mg_flecs_set_host(
    ecs_os_api_malloc_t malloc_, ecs_os_api_calloc_t calloc_, ecs_os_api_realloc_t realloc_, ecs_os_api_free_t free_,
    ecs_os_api_log_t log_)
{
    ecs_os_set_api_defaults();
    ecs_os_api_t api = ecs_os_get_api();
    api.malloc_ = malloc_;
    api.calloc_ = calloc_;
    api.realloc_ = realloc_;
    api.free_ = free_;
    api.log_ = log_;
    // Without this call, flecs puts its defaults back when the world opens.
    ecs_os_set_api(&api);
    // The call does nothing after the first time, and the library can stay in memory between two loads of the gem.
    ecs_os_api = api;
}

// Gives what a change goes to. flecs locks what an open query reads, so a change then waits in a stage of flecs.
static ecs_world_t *target_of(World *world)
{
    return world->open_queries ? ecs_get_stage(world->flecs, 0) : world->flecs;
}

EXPORT World *mg_flecs_open_world(void)
{
    World *world = ecs_os_malloc(sizeof(World));
    *world = (World){ .flecs = ecs_mini() };
    world->mismatch = ecs_new(world->flecs);
    return world;
}

EXPORT void mg_flecs_close_world(World *world)
{
    ecs_fini(world->flecs);
    while (world->free_cursors) {
        Cursor *cursor = world->free_cursors;
        world->free_cursors = cursor->next_free;
        ecs_os_free(cursor);
    }
    ecs_os_free(world);
}

EXPORT ecs_entity_t mg_flecs_create(World *world) { return ecs_new(target_of(world)); }

EXPORT bool mg_flecs_is_alive(World *world, ecs_entity_t entity)
{
    return entity && ecs_is_alive(world->flecs, entity);
}

EXPORT void mg_flecs_delete(World *world, ecs_entity_t entity)
{
    if (mg_flecs_is_alive(world, entity)) ecs_delete(target_of(world), entity);
}

// Gives the size of a component, or 0 for a tag, which has no data.
static size_t size_of(World *world, ecs_entity_t component)
{
    const ecs_type_info_t *type = ecs_get_type_info(world->flecs, component);
    return type ? (size_t)type->size : 0;
}

// Gives 0 if the name has a type of a different size or alignment. The size 0 makes a tag.
EXPORT ecs_entity_t mg_flecs_register_component(World *world, const char *name, int32_t size, int32_t alignment)
{
    ecs_entity_t known = ecs_lookup_child(world->flecs, 0, name);
    if (known && !size) return known;
    if (known) {
        const ecs_type_info_t *type = ecs_get_type_info(world->flecs, known);
        if (type->size == size && type->alignment == alignment) return known;
        // One time for each name, because a program can ask for the component in each frame.
        if (!ecs_has_id(world->flecs, known, world->mismatch)) {
            ecs_add_id(world->flecs, known, world->mismatch);
            char message[512];
            snprintf(message, sizeof(message),
                "Component '%s' has the size %d and the alignment %d, but a part of the app uses %d and %d. "
                "Start the app again.", name, type->size, type->alignment, size, alignment);
            ecs_os_api.log_(-3, __FILE__, __LINE__, message);
        }
        return 0;
    }
    // An empty separator, because the name of a C3 type has a "." and flecs makes a path of it.
    ecs_entity_desc_t entity = { .name = name, .sep = "", .use_low_id = size > 0 };
    if (!size) return ecs_entity_init(world->flecs, &entity);
    ecs_component_desc_t desc = {
        .entity = ecs_entity_init(world->flecs, &entity),
        .type = { .size = size, .alignment = alignment, .hooks = { .ctor = flecs_default_ctor } },
    };
    return ecs_component_init(world->flecs, &desc);
}

EXPORT void *mg_flecs_add(World *world, ecs_entity_t entity, ecs_entity_t component)
{
    if (!component || !mg_flecs_is_alive(world, entity)) return NULL;
    size_t size = size_of(world, component);
    if (!size) {
        ecs_add_id(target_of(world), entity, component);
        return NULL;
    }
    return ecs_ensure_id(target_of(world), entity, component, size);
}

EXPORT void *mg_flecs_get(World *world, ecs_entity_t entity, ecs_entity_t component)
{
    if (!component || !mg_flecs_is_alive(world, entity) || !size_of(world, component)) return NULL;
    return ecs_get_mut_id(world->flecs, entity, component);
}

EXPORT bool mg_flecs_has(World *world, ecs_entity_t entity, ecs_entity_t component)
{
    return component && mg_flecs_is_alive(world, entity) && ecs_has_id(world->flecs, entity, component);
}

EXPORT void mg_flecs_remove(World *world, ecs_entity_t entity, ecs_entity_t component)
{
    if (component && mg_flecs_is_alive(world, entity)) ecs_remove_id(target_of(world), entity, component);
}

// Gives null if a component has no id.
EXPORT Cursor *mg_flecs_query_start(World *world, const ecs_entity_t *components, size_t count)
{
    ecs_query_desc_t desc = { 0 };
    for (size_t i = 0; i < count; i++) {
        if (!components[i]) return NULL;
        desc.terms[i].id = components[i];
    }
    ecs_query_t *query = ecs_query_init(world->flecs, &desc);
    if (!query) return NULL;
    Cursor *cursor = world->free_cursors;
    if (cursor) world->free_cursors = cursor->next_free;
    else cursor = ecs_os_malloc(sizeof(Cursor));
    cursor->query = query;
    cursor->iter = ecs_query_iter(world->flecs, query);
    world->open_queries++;
    return cursor;
}

// Gives the number of entities in the next chunk, or 0 when no chunk is left.
EXPORT int32_t mg_flecs_query_next(Cursor *cursor, const ecs_entity_t **entities, void **columns)
{
    if (!cursor || !cursor->query) return 0;
    ecs_iter_t *iter = &cursor->iter;
    while (ecs_query_next(iter)) {
        if (!iter->count) continue;
        *entities = iter->entities;
        for (int8_t i = 0; i < iter->field_count; i++) {
            size_t size = ecs_field_size(iter, i);
            columns[i] = size ? ecs_field_w_size(iter, size, i) : NULL;
        }
        return iter->count;
    }
    // flecs frees the iterator at its end, so mg_flecs_query_end must not free it again.
    ecs_query_fini(cursor->query);
    cursor->query = NULL;
    return 0;
}

EXPORT void mg_flecs_query_end(World *world, Cursor *cursor)
{
    if (!cursor) return;
    if (cursor->query) {
        ecs_iter_fini(&cursor->iter);
        ecs_query_fini(cursor->query);
    }
    cursor->next_free = world->free_cursors;
    world->free_cursors = cursor;
    if (--world->open_queries == 0) ecs_merge(ecs_get_stage(world->flecs, 0));
}
