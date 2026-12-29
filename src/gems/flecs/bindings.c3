<* The functions of `wrapper.c`, which has flecs in it. *>
module flecs_c;

typedef World = void*;

typedef Cursor = void*;

alias MallocFn = fn void*(int size);

alias CallocFn = fn void*(int size);

alias ReallocFn = fn void*(void* ptr, int size);

alias FreeFn = fn void(void* ptr);

alias LogFn = fn void(int level, ZString file, int line, ZString message);

extern fn void set_host(
    MallocFn malloc,
    CallocFn calloc,
    ReallocFn realloc,
    FreeFn free,
    LogFn log
) @cname("mg_flecs_set_host");
extern fn World open_world() @cname("mg_flecs_open_world");
extern fn void close_world(World world) @cname("mg_flecs_close_world");
extern fn ulong create(World world) @cname("mg_flecs_create");
extern fn bool is_alive(World world, ulong entity) @cname("mg_flecs_is_alive");
extern fn void delete(World world, ulong entity) @cname("mg_flecs_delete");
extern fn ulong register_component(
    World world,
    ZString name,
    int size,
    int alignment
) @cname("mg_flecs_register_component");
extern fn void* add(World world, ulong entity, ulong component) @cname("mg_flecs_add");
extern fn void* get(World world, ulong entity, ulong component) @cname("mg_flecs_get");
extern fn bool has(World world, ulong entity, ulong component) @cname("mg_flecs_has");
extern fn void remove(World world, ulong entity, ulong component) @cname("mg_flecs_remove");
extern fn Cursor query_start(World world, ulong* components, usz count) @cname("mg_flecs_query_start");
extern fn int query_next(Cursor cursor, ulong** entities, void** columns) @cname("mg_flecs_query_next");
extern fn void query_end(World world, Cursor cursor) @cname("mg_flecs_query_end");
