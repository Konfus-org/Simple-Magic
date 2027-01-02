<* The world and the files that the tests of the renderer share. *>
module magic::tests::graphics;
import magic, magic::ecs::components, magic::tests::ecs::domains;

// --- Constants and faults ---

const ulong HOUSE = 1;

const ulong TREE = 2;

const ulong PLAIN = 3;

const ulong BRICK = 4;

const ulong PICTURE = 5;

const ulong WAVE = 6;

const ulong FOAM = 8;

const ulong SCREEN = 9;

const ulong MONITOR = 10;

const FakeFile[*] FILES = {
    { "house.model", "{}" },
    { "house.model.meta", `{ "id": 1 }` },
    { "tree.model", "{}" },
    { "tree.model.meta", `{ "id": 2 }` },
    { "plain.material", `{ "roughness": 0.5 }` },
    { "plain.material.meta", `{ "id": 3 }` },
    { "brick.material", `{ "color_map": 5, "normal_map": 5 }` },
    { "brick.material.meta", `{ "id": 4 }` },
    { "a.picture", "pixels" },
    { "a.picture.meta", `{ "id": 5 }` },
    {
        "wave.material",
        `{ "shader": 7, "values": { "speed": 2 }, "textures": { "floor": 5, "normal_map": 5 } }`
    },
    { "wave.material.meta", `{ "id": 6 }` },
    { "a.program", "code" },
    { "a.program.meta", `{ "id": 7 }` },
    { "foam.material", `{ "shader": 7, "color_map": 5, "normal_map": 5 }` },
    { "foam.material.meta", `{ "id": 8 }` },
    { "screen.texture", `{ "width": 4, "height": 2 }` },
    { "screen.texture.meta", `{ "id": 9 }` },
    { "monitor.material", `{ "color_map": 9, "normal_map": 9 }` },
    { "monitor.material.meta", `{ "id": 10 }` },
};

<* The places in `FILES` of what a test changes. *>
const usz HOUSE_FILE = 0;

const usz PLAIN_FILE = 4;

const usz PICTURE_FILE = 8;

const usz PROGRAM_FILE = 12;

const usz SCREEN_FILE = 16;

// --- Public API ---

<* Runs the body with an app that has `FILES` and an empty world. *>
macro @with_scene(; @body(app::Application* app, Machine* machine))
{
    FakeEntities entities; // It must outlive the app, which empties the world when it closes.
    support::@with_app(files: FILES[..]; app::Application* app, Machine* machine)
    {
        app.world.entities = domains::ENTITIES;
        app.world.backend = &entities;
        app.assets.register_serializer(
            assets::serializer{assets::Texture}({ "picture" }, &try_load_picture, &unload_picture)
        );
        app.assets.register_serializer(
            assets::serializer{assets::Shader}({ "program" }, &try_load_program, &unload_program)
        );
        @body(app, machine);
    };
}

<*
 Puts a model in the world, and loads its assets as a domain does.

 @param [&inout] app
 @param x : "its place"
*>
fn ecs::Entity add_model(app::Application* app, ulong model, ulong material, float x = 0)
{
    components::Renderer look = { .model = { model } };
    look.materials[0] = { material };
    assets::load(&app.assets, &look);
    components::Transform place = components::DEFAULT_TRANSFORM;
    place.position.x = x;
    ecs::Entity entity = app.world.create();
    app.world.set(entity, place);
    app.world.set(entity, look);
    return entity;
}

<*
 @param [&inout] app
 @param x : "its place"
*>
fn void add_light(app::Application* app, components::Light light, float x = 0)
{
    components::Transform place = components::DEFAULT_TRANSFORM;
    place.position.x = x;
    ecs::Entity entity = app.world.create();
    app.world.set(entity, place);
    app.world.set(entity, light);
}

<*
 Puts a camera in the world, and loads its target as a domain does.

 @param [&inout] app
 @param x : "its place"
 @param camera : "with the lens of `DEFAULT_CAMERA`"
*>
fn ecs::Entity add_camera(app::Application* app, float x, components::Camera camera = {})
{
    camera.field_of_view = 60;
    camera.near = 1;
    camera.far = 100;
    assets::load(&app.assets, &camera);
    components::Transform place = components::DEFAULT_TRANSFORM;
    place.position.x = x;
    ecs::Entity entity = app.world.create();
    app.world.set(entity, place);
    app.world.set(entity, camera);
    return entity;
}

<*
 Draws one frame.

 @param [&inout] app
*>
fn bool draw(app::Application* app) => app.renderer.draw(&app.window, &app.world);

<*
 Gives a file a new text, as a person does while the app runs.

 @param [&inout] app
 @param [&inout] machine
*>
fn void change(app::Application* app, Machine* machine, usz file, String text) => @pool()
{
    machine.files[file].text = text;
    app.assets.reload(string::tformat("Assets/%s", machine.files[file].name));
}

<*
 Gives the place of a line in the calls of the renderer, or -1 if it is not there.

 @param [&in] machine
*>
fn sz place_of(Machine* machine, String call)
{
    foreach (i, line : machine.calls.messages) if (line == call) return i;
    return -1;
}

// --- Private API ---

<*
 @param [&in] source
 @param [&inout] texture
*>
fn void? try_load_picture(assets::Source* source, assets::Texture* texture)
{
    if (!source.data.len) return NOT_FOUND~;
    texture.pixels = alloc::new_array(source.registry.allocator, char, 4);
    texture.width = 1;
    texture.height = 1;
}

<*
 @param [&inout] registry
 @param [&inout] texture
*>
fn void unload_picture(assets::Registry* registry, assets::Texture* texture)
{
    alloc::free(registry.allocator, texture.pixels);
}

<*
 @param [&in] source
 @param [&inout] shader
*>
fn void? try_load_program(assets::Source* source, assets::Shader* shader)
{
    if (!source.data.len) return NOT_FOUND~;
}

<*
 @param [&inout] registry
 @param [&inout] shader
*>
fn void unload_program(assets::Registry* registry, assets::Shader* shader)
{
    alloc::free(registry.allocator, shader.code);
}
