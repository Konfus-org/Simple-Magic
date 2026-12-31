<* The functions of `wrapper.cpp`, which has Filament in it. *>
module filament_c;

typedef State = void*;

typedef Mesh = void*;

typedef Texture = void*;

typedef Shader = void*;

typedef Material = void*;

constset Backend : CInt
{
    DEFAULT = 0,
    OPENGL = 1,
    VULKAN = 2,
    METAL = 3,
}

alias LogFn = fn void(void* context, CInt is_error, ZString message);

extern fn State open(void* window, Backend backend, LogFn log, void* log_context) @cname("mg_filament_open");
extern fn void close(State state) @cname("mg_filament_close");
extern fn bool is_lost(State state) @cname("mg_filament_is_lost");
extern fn ZString backend_name(State state) @cname("mg_filament_backend_name");
extern fn Mesh create_mesh(
    State state,
    void* vertices,
    uint vertex_count,
    uint* indices,
    uint index_count
) @cname("mg_filament_create_mesh");
extern fn void destroy_mesh(State state, Mesh mesh) @cname("mg_filament_destroy_mesh");
extern fn Texture create_texture(
    State state,
    char* pixels,
    uint width,
    uint height,
    bool is_color
) @cname("mg_filament_create_texture");
extern fn Texture create_target(State state, uint width, uint height) @cname("mg_filament_create_target");
extern fn void destroy_texture(State state, Texture texture) @cname("mg_filament_destroy_texture");
extern fn Shader create_shader(State state, ZString name, char* code, usz size) @cname("mg_filament_create_shader");
extern fn char* compile_shader(
    State state,
    char* text,
    usz size,
    usz* code_size,
    LogFn log,
    void* log_context
) @cname("mg_filament_compile_shader");
extern fn void free_code(char* code) @cname("mg_filament_free_code");
extern fn void destroy_shader(State state, Shader shader) @cname("mg_filament_destroy_shader");
extern fn Material create_material(
    State state,
    Shader shader,
    float* color,
    float metallic,
    float roughness,
    Texture color_map,
    bool is_placeholder
) @cname("mg_filament_create_material");
extern fn bool set_value(
    Material material,
    ZString name,
    float* numbers,
    uint count
) @cname("mg_filament_set_value");
extern fn bool set_texture(
    State state,
    Material material,
    ZString name,
    Texture texture
) @cname("mg_filament_set_texture");
extern fn void destroy_material(State state, Material material) @cname("mg_filament_destroy_material");
extern fn bool has_area(void* window) @cname("mg_filament_has_area");
extern fn bool begin_frame(State state, uint width, uint height) @cname("mg_filament_begin_frame");
extern fn void add_view(
    State state,
    Texture target,
    float* area,
    char layers,
    float* position,
    float* rotation,
    float field_of_view,
    float near,
    float far
) @cname("mg_filament_add_view");
extern fn void set_sun(State state, float* rotation, float* color, float intensity) @cname("mg_filament_set_sun");
extern fn void start_lamps(State state) @cname("mg_filament_start_lamps");
extern fn void add_lamp(
    State state,
    bool is_spot,
    float* position,
    float* rotation,
    float* color,
    float intensity,
    float range,
    float angle
) @cname("mg_filament_add_lamp");
extern fn void end_lamps(State state) @cname("mg_filament_end_lamps");
extern fn void start_draws(State state) @cname("mg_filament_start_draws");
extern fn void draw(
    State state,
    Mesh mesh,
    Material material,
    float* position,
    float* rotation,
    float* scale,
    char layer
) @cname("mg_filament_draw");
extern fn void end_draws(State state) @cname("mg_filament_end_draws");
extern fn void present(State state) @cname("mg_filament_present");
