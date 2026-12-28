<* The functions of `wrapper.c`, which has Assimp in it. *>
module assimp_c;

typedef Scene = void*;

alias OpenFn = fn char*(void* context, ZString path, usz* size);

alias CloseFn = fn void(void* context, char* data, usz size);

struct Reader
{
    void* context;
    OpenFn open;
    CloseFn close;
}

extern fn Scene open_scene(ZString path, Reader reader) @cname("mg_assimp_open_scene");
extern fn void close_scene(Scene scene) @cname("mg_assimp_close_scene");
extern fn ZString error() @cname("mg_assimp_error");
extern fn uint count_meshes(Scene scene) @cname("mg_assimp_count_meshes");
extern fn void measure_mesh(
    Scene scene,
    uint index,
    uint* vertices,
    uint* triangles,
    uint* material
) @cname("mg_assimp_measure_mesh");
extern fn void copy_mesh(Scene scene, uint index, float* vertices, uint* indices) @cname("mg_assimp_copy_mesh");
