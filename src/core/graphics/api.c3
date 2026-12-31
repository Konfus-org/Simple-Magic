<* The renderer: the table of functions that a graphics gem can replace. *>
module magic::graphics;
import magic, magic::ecs::components;

// --- Constants and faults ---

const graphics::Api DEFAULTS = {
    .init = fn(renderer, backend, window) => false,
    .shutdown = fn(renderer) {},
    .upload_mesh = fn(renderer, model) => {},
    .drop_mesh = fn(renderer, mesh) {},
    .upload_texture = fn(renderer, texture, is_color) => {},
    .make_texture = fn(renderer, width, height) => {},
    .drop_texture = fn(renderer, texture) {},
    .upload_shader = fn(renderer, id, shader) => {},
    .drop_shader = fn(renderer, shader) {},
    .begin_frame = fn(renderer, window) => false,
    .begin_scene = fn(renderer) {},
    .add_sun = fn(renderer, rotation, color, intensity) {},
    .add_point_light = fn(renderer, position, color, intensity, range) {},
    .add_spot_light = fn(renderer, position, rotation, color, intensity, range, angle) {},
    .draw = fn(renderer, mesh, materials, transforms, layer) {},
    .end_scene = fn(renderer) {},
    .begin_view = fn(renderer, view, target) {},
    .end_view = fn(renderer) {},
    .present = fn(renderer) {},
};

// --- Types ---

<* The graphics library that a renderer draws with. *>
enum Backend : char
{
    NONE,
    OPENGL,
    VULKAN,
    D3D11,
    D3D12,
    METAL,
}

<*
 The functions of a renderer, each of which a graphics gem can replace. They know nothing of the world: `Renderer.draw`
 reads the world and calls them in this order in each frame:

     begin_frame
       begin_scene
         add_sun  add_point_light  add_spot_light  draw
       end_scene
       begin_view  end_view    for each camera
     present
*>
struct Api
{
    // The app calls `init` only when it opens. It calls `shutdown` before each close of the window and when the app
    // closes, so a renderer must take a second `shutdown`. To replace the renderer of an open app, call
    // `Renderer.close` before the load of the new gem and `init` after it, or the new renderer gets the meshes of the
    // old one to drop, and the device of the old one stays open. For the same reason, a gem that still has the renderer
    // calls `Renderer.close` in its `on_unload`, while its functions are still here.
    graphics::InitFn init;
    graphics::ShutdownFn shutdown;

    // `Resources` drops each thing that it uploads, before `shutdown`. It drops nothing that the last scene drew.
    graphics::UploadMeshFn upload_mesh;
    graphics::DropMeshFn drop_mesh;
    graphics::UploadTextureFn upload_texture;
    graphics::MakeTextureFn make_texture;
    graphics::DropTextureFn drop_texture;
    graphics::UploadShaderFn upload_shader;
    graphics::DropShaderFn drop_shader;

    graphics::BeginFrameFn begin_frame;
    graphics::SceneFn begin_scene;
    graphics::AddSunFn add_sun;
    graphics::AddPointLightFn add_point_light;
    graphics::AddSpotLightFn add_spot_light;
    graphics::DrawFn draw;
    graphics::SceneFn end_scene; // After it, the renderer uses nothing that this scene did not draw.
    graphics::BeginViewFn begin_view;
    // graphics::DrawScreenFn draw_screen; // Later: a shader on the whole view, for a custom effect after the scene.
    graphics::EndViewFn end_view;
    graphics::PresentFn present;
}

<* The meshes of a model on the GPU. Null for a model that the renderer cannot draw. *>
typedef Mesh = void*;

<* A picture on the GPU. Null for one that the renderer cannot have. *>
typedef Texture = void*;

<* A shader on the GPU. Null for one that the renderer cannot use, and for the shader of the renderer. *>
typedef Shader = void*;

<* How a surface looks, with the textures and the shader that are on the GPU. *>
struct Material
{
    ulong id; // Of the asset. 0 for `assets::DEFAULT_MATERIAL`. A placeholder has one that no asset has.
    ulong version; // A renderer can keep what it makes from a material until the version of its id changes.
    graphics::Shader shader; // Null for the shader of the renderer.
    bool is_placeholder; // It is for `src/core/resources/placeholder.glsl`, with a message in its `color_map`.
    maths::Vector4 color; // This and the next four fields are for each shader that has a parameter with the name.
    graphics::Texture color_map; // Null for white.
    graphics::Texture normal_map; // Null for a flat surface.
    float metallic;
    float roughness;
    assets::ShaderValue[] values; // Not owned.
    graphics::ShaderTexture[] textures; // Not owned.
}

<* The texture for one parameter of a shader. *>
struct ShaderTexture
{
    String name; // Of the parameter. Not owned.
    graphics::Texture texture; // Null for white, or flat for the name `normal_map`.
}

<* From where a view sees the scene, and what of it. *>
struct View
{
    maths::Vector3 position;
    maths::Quaternion rotation; // It looks along its +Z.
    float field_of_view; // From the bottom to the top of the picture, in degrees.
    float near; // In metres.
    float far; // In metres.
    maths::Area area; // The part of the window or the texture that it fills.
    char layers; // One bit for each layer that it sees. The lowest bit is layer 0.
}

<*
 @param [&inout] renderer
 @param [&in] window
*>
alias InitFn = fn bool(graphics::Renderer* renderer, graphics::Backend backend, platform::Window* window);

<* @param [&inout] renderer *>
alias ShutdownFn = fn void(graphics::Renderer* renderer);

<*
 @param [&inout] renderer
 @param [&in] model
*>
alias UploadMeshFn = fn graphics::Mesh(graphics::Renderer* renderer, assets::Model* model);

<* @param [&inout] renderer *>
alias DropMeshFn = fn void(graphics::Renderer* renderer, graphics::Mesh mesh);

<*
 @param [&inout] renderer
 @param [&in] texture
 @param is_color : "false for numbers that are not colours, such as those of a normal map"
*>
alias UploadTextureFn = fn graphics::Texture(graphics::Renderer* renderer, assets::Texture* texture, bool is_color);

<*
 Makes a texture that a view can draw into. It is black until then. `drop_texture` drops it.

 @param [&inout] renderer
 @param width : "in pixels, more than 0"
 @param height : "in pixels, more than 0"
*>
alias MakeTextureFn = fn graphics::Texture(graphics::Renderer* renderer, uint width, uint height);

<* @param [&inout] renderer *>
alias DropTextureFn = fn void(graphics::Renderer* renderer, graphics::Texture texture);

<*
 @param [&inout] renderer
 @param id : "of the asset, for the log"
 @param [&in] shader
*>
alias UploadShaderFn = fn graphics::Shader(graphics::Renderer* renderer, ulong id, assets::Shader* shader);

<* @param [&inout] renderer *>
alias DropShaderFn = fn void(graphics::Renderer* renderer, graphics::Shader shader);

<*
 A renderer whose GPU is gone can open it again here. It must call `Resources.clear` first, and the frame then uploads
 what it needs.

 @param [&inout] renderer
 @param [&in] window
 @return "false to skip this frame, such as when the window is minimized"
*>
alias BeginFrameFn = fn bool(graphics::Renderer* renderer, platform::Window* window);

<* @param [&inout] renderer *>
alias SceneFn = fn void(graphics::Renderer* renderer);

<*
 Gives the scene its sun, at most one time in a scene. A scene with none has no sun.

 @param [&inout] renderer
 @param intensity : "in lux"
*>
alias AddSunFn = fn void(
    graphics::Renderer* renderer,
    maths::Quaternion rotation,
    maths::Vector3 color,
    float intensity
);

<*
 @param [&inout] renderer
 @param intensity : "in lux at 1 metre"
 @param range : "in metres"
*>
alias AddPointLightFn = fn void(
    graphics::Renderer* renderer,
    maths::Vector3 position,
    maths::Vector3 color,
    float intensity,
    float range
);

<*
 @param [&inout] renderer
 @param intensity : "in lux at 1 metre"
 @param range : "in metres"
 @param angle : "from one side of the cone to the other, in degrees"
*>
alias AddSpotLightFn = fn void(
    graphics::Renderer* renderer,
    maths::Vector3 position,
    maths::Quaternion rotation,
    maths::Vector3 color,
    float intensity,
    float range,
    float angle
);

<*
 Puts a model in the scene, one time for each transform.

 @param [&inout] renderer
 @param mesh : "not null"
 @param [in] materials : "one for each slot of the mesh; the last one is for each slot after them"
 @param [in] transforms
 @param layer : "only a view that sees it shows the model; no view sees one that is more than 7"
*>
alias DrawFn = fn void(
    graphics::Renderer* renderer,
    graphics::Mesh mesh,
    graphics::Material[] materials,
    components::Transform[] transforms,
    char layer
);

<*
 Draws the scene into the window or into a texture. A later view draws over the ones before it, and shows what they
 drew into a texture. The part of the window that no view fills is black, and that of a texture stays as it was. A view
 does not show a model whose material has `target`, because the GPU cannot read a texture and draw into it at the same
 time.

 @param [&inout] renderer
 @param [&in] view
 @param target : "from `make_texture`, or null for the window"
*>
alias BeginViewFn = fn void(graphics::Renderer* renderer, graphics::View* view, graphics::Texture target);

<* @param [&inout] renderer *>
alias EndViewFn = fn void(graphics::Renderer* renderer);

<*
 Shows the frame, then waits until the GPU can take the next one. The main loop thus runs one time for each frame that a
 person sees. The wait must end, also when the GPU is gone.

 @param [&inout] renderer
*>
alias PresentFn = fn void(graphics::Renderer* renderer);
