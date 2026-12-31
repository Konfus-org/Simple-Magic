<* The QA app: it runs the engine with the gems of the gem folder, and checks the run when the app exits. *>
module qa;
import magic;

// --- Constants and faults ---

const usz QA_ENTITIES = 100;

<* A picture of 2 by 2 pixels: red and green above blue and white. *>
const char[*] QA_BMP = x"424D460000000000000036000000" // The header of the file.
    x"28000000020000000200000001001800000000001000000000000000000000000000000000000000"
    x"FF0000FFFFFF00000000FF00FF000000";

<* One triangle at two nodes. The second node is a mirror. *>
const String QA_MIRROR = `{
    "asset": { "version": "2.0" }, "scene": 0, "scenes": [{ "nodes": [0, 1] }],
    "nodes": [{ "mesh": 0 }, { "mesh": 0, "scale": [-1, 1, 1] }],
    "meshes": [{ "primitives": [{ "attributes": { "POSITION": 0 } }] }],
    "accessors": [
        { "bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3", "min": [0, 0, 0], "max": [1, 1, 0] }
    ],
    "bufferViews": [{ "buffer": 0, "byteLength": 36 }],
    "buffers": [
        {
            "byteLength": 36,
            "uri": "data:application/octet-stream;base64,AAAAAAAAAAAAAAAAAACAPwAAAAAAAAAAAAAAAAAAgD8AAAAA"
        }
    ]
}`;

<* A model whose second file has fewer bytes than it says. *>
const String QA_SHORT = `{
    "asset": { "version": "2.0" }, "scene": 0, "scenes": [{ "nodes": [0] }], "nodes": [{ "mesh": 0 }],
    "meshes": [{ "primitives": [{ "attributes": { "POSITION": 0 } }] }],
    "accessors": [{ "bufferView": 0, "componentType": 5126, "count": 3, "type": "VEC3" }],
    "bufferViews": [{ "buffer": 0, "byteLength": 36 }],
    "buffers": [{ "byteLength": 36, "uri": "short.bin" }]
}`;

<* The files that QA loads with the loaders of the gems. They are here, so that the build output has only the app. *>
const QaFile[*] QA_FILES = {
    { "QA/triangle.obj", "v 0 0 0\nv 1 0 0\nv 0 1 0\nvt 0 0\nvt 1 0\nvt 0 1\nf 1/1 2/2 3/3\n" },
    { "QA/triangle.obj.meta", `{ "id": 1, "type": "Model", "origin": [0, 1, 0] }` },
    { "QA/mirror.gltf", QA_MIRROR },
    { "QA/mirror.gltf.meta", `{ "id": 3, "type": "Model" }` },
    { "QA/short.gltf", QA_SHORT },
    { "QA/short.gltf.meta", `{ "id": 4, "type": "Model" }` },
    { "QA/short.bin", "cut" },
    { "QA/colors.bmp", (String)&QA_BMP },
    { "QA/colors.bmp.meta", `{ "id": 2, "type": "Texture" }` },
};

// --- Types ---

<* An allocator that is the heap with a tally on the side. *>
struct CountingAllocator (Allocator)
{
    usz allocs;
    usz frees;
}

<* A component that QA puts on entities, to use the world of the ECS gem. *>
struct Counter
{
    usz frames;
}

<* What QA asks of the world. *>
struct Counted
{
    Counter* counter; // Not owned.
}

<* A file that is only in memory. *>
struct QaFile
{
    String path; // Not owned.
    String data; // Not owned.
}

<* What QA keeps across frames, and across warm reloads. *>
struct Qa (app::Hooks)
{
    CountingAllocator counting;
    usz events_heard;
    usz updates;
    usz fixed_updates;
    chrono::Millis stats_timer;
    usz entities_seen; // By the query of the last frame.
}

// --- Public API ---

fn int main(String[] args)
{
    Qa qa;
    app::Application app;
    return app.run(args, { .hooks = &qa, .backing = &qa.counting });
}

// --- Private API ---

<* @param [&inout] self *>
fn void*? CountingAllocator.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
    self.allocs++;
    return mem.acquire(size, init_type, alignment);
}

<*
 @param [&inout] self
 @param [inout] ptr
*>
fn void*? CountingAllocator.resize(
    &self,
    void* ptr,
    sz new_size,
    sz alignment
) @dynamic => mem.resize(ptr, new_size, alignment);

<*
 @param [&inout] self
 @param [inout] ptr
*>
fn void CountingAllocator.release(&self, void* ptr, bool aligned) @dynamic
{
    if (ptr) self.frees++;
    mem.release(ptr, aligned);
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Qa.on_init(&self, app::Application* app) @dynamic
{
    app.log.info("QA heard on_init.");
    for (usz i; i < QA_ENTITIES; i++)
    {
        app.world.set(app.world.create(), (Counter){ .frames = 1 });
    }
    // One more, which the query of the first frame deletes.
    app.world.add(app.world.create(), Counter);
    self.check_gems(app);
    self.check_stamps(app);
    self.check_loaders(app);
    if (app.gems.find("flecs")) self.check_tags(app);
}

<*
 Makes sure that each gem of the gem folder loaded. One that did not, such as a gem whose library is not in the folder
 of the app, would skip its own checks.

 @param [&in] self
 @param [&inout] app
*>
fn void Qa.check_gems(&self, app::Application* app) => @pool()
{
    sz files;
    foreach (name : app.files.read_dir(tmem, app.dirs.gem_folder))
    {
        if (name.ends_with(platform::LIBRARY_EXT)) files++;
    }
    debug::@assert_true(
        &app.log,
        files == app.gems.loaded.len(),
        "the gem folder has %d gems, and %d of them loaded",
        files,
        app.gems.loaded.len()
    );
}

<*
 Makes sure that the two ways to read the stamp of a file give the same one, because a watch uses both.

 @param [&in] self
 @param [&inout] app
*>
fn void Qa.check_stamps(&self, app::Application* app) => @pool()
{
    String folder = app.dirs.gem_folder;
    sz files;
    foreach (file : app.files.stat_dir(tmem, folder))
    {
        String path = string::tformat("%s/%s", folder, file.name);
        chrono::Nanos modified = app.files.modified_time(path);
        debug::@assert_true(
            &app.log,
            modified != 0 && modified == file.modified && file.is_folder == app.files.has_dir(path),
            "'%s' has the stamps %d and %d",
            path,
            modified,
            file.modified
        );
        files++;
    }
    debug::@assert_true(
        &app.log,
        files == app.files.read_dir(tmem, folder).len,
        "stat_dir found %d entries in '%s', and read_dir did not",
        files,
        folder
    );
}

<*
 Puts tags on two entities, one of them during a loop, and takes them away.

 @param [&in] self
 @param [&inout] app
*>
fn void Qa.check_tags(&self, app::Application* app)
{
    const String TAG = "1.north"; // flecs reads a number at the start of a name, and a dot, in its own way.
    ecs::World* world = &app.world;
    ecs::Entity first = world.create();
    ecs::Entity second = world.create();
    defer world.delete(first);
    defer world.delete(second);

    world.add_tag(first, TAG);
    world.@each_tagged(TAG; ecs::Entity entity) { world.add_tag(second, TAG); };
    usz tagged;
    world.@each_tagged(TAG; ecs::Entity entity) { tagged++; };
    debug::@assert_true(&app.log, tagged == 2, "%d entities have the tag and not 2", tagged);

    world.remove_tag(first, TAG);
    debug::@assert_true(
        &app.log,
        !world.has_tag(first, TAG) && world.has_tag(second, TAG) && !world.has_tag(second, "north"),
        "an entity has a tag that it must not have, or lost one"
    );
}

<*
 Loads the files of QA with the asset loaders of the app, which the gems registered.

 @param [&in] self
 @param [&inout] app
*>
fn void Qa.check_loaders(&self, app::Application* app)
{
    platform::FileSystem files = {
        .api = {
            .has_file = &has_qa_file,
            .has_dir = fn(files, path) => true,
            .read_dir = &read_qa_dir,
            .try_read_file = &try_read_qa_file,
        },
    };
    assets::Registry registry;
    registry.init(app.memory.allocator(ASSET), &files, &app.log, "QA");
    defer registry.free();
    foreach (loader : app.assets.loaders) registry.register_loader(loader);

    if (app.gems.find("assimp"))
    {
        assets::Handle{assets::Model} triangle = { 1 };
        assets::Model* model = assets::try_load(&registry, triangle) ?? null;
        debug::@assert_true(&app.log, model && is_qa_triangle(model), "the assimp gem loaded a wrong triangle");
        assets::Handle{assets::Model} mirror = { 3 };
        model = assets::try_load(&registry, mirror) ?? null;
        debug::@assert_true(&app.log, model && is_qa_mirror(model), "the assimp gem loaded a mirror inside out");
        // The ledger of the app stops it at the end if the gem kept a file of the model open.
        assets::Handle{assets::Model} cut = { 4 };
        model = assets::try_load(&registry, cut) ?? null;
        debug::@assert_true(&app.log, !model, "the assimp gem loaded a model with a file that is cut off");
    }
    if (app.gems.find("SDL_textures"))
    {
        assets::Handle{assets::Texture} colors = { 2 };
        assets::Texture* texture = assets::try_load(&registry, colors) ?? null;
        char[*] pixels = x"FF0000FF 00FF00FF 0000FFFF FFFFFFFF";
        debug::@assert_true(
            &app.log,
            texture && texture.width == 2 && texture.height == 2 && texture.pixels == pixels[..],
            "the SDL_textures gem loaded a wrong picture"
        );
    }
}

<*
 Says if the triangle has the axes, the origin, the front and the UV of the engine, and not those of its file.

 @param [&in] model
*>
fn bool is_qa_triangle(assets::Model* model)
{
    if (model.meshes.len != 1 || model.meshes[0].vertices.len != 3 || model.meshes[0].indices.len != 3) return false;
    assets::Vertex[] vertices = model.meshes[0].vertices;
    maths::Vector3[3] corners;
    foreach (i, index : model.meshes[0].indices)
    {
        corners[i] = vertices[index].position;
        if (vertices[index].normal != { 0, 0, 1 }) return false;
        // The bottom left corner of the texture is on the corner at the origin of the file.
        if (corners[i] == { 0, -1, 0 } && vertices[index].uv != { 0, 1 }) return false;
    }
    // Clockwise as seen from +Z. The place where the list starts has no meaning.
    foreach (i, corner : corners)
    {
        if (corner != { 0, -1, 0 }) continue;
        return corners[(i + 1) % 3] == { 0, 0, 0 } && corners[(i + 2) % 3] == { -1, -1, 0 };
    }
    return false;
}

<*
 Says if the front of each triangle is on the side of its normals.

 @param [&in] model
*>
fn bool is_qa_mirror(assets::Model* model)
{
    if (model.meshes.len != 1 || model.meshes[0].indices.len != 6) return false;
    assets::Mesh mesh = model.meshes[0];
    for (usz i; i < mesh.indices.len; i += 3)
    {
        assets::Vertex a = mesh.vertices[mesh.indices[i]];
        assets::Vertex b = mesh.vertices[mesh.indices[i + 1]];
        assets::Vertex c = mesh.vertices[mesh.indices[i + 2]];
        maths::Vector3 front = (b.position - a.position).cross(c.position - a.position);
        if (front.dot(a.normal) <= 0) return false;
    }
    return true;
}

<* @param [&in] files *>
fn bool has_qa_file(platform::FileSystem* files, String path)
{
    foreach (file : QA_FILES)
    {
        if (file.path == path) return true;
    }
    return false;
}

<* @param [&in] files *>
fn String[] read_qa_dir(platform::FileSystem* files, Allocator allocator, String path, bool recursive)
{
    String[] names = alloc::new_array(allocator, String, QA_FILES.len);
    foreach (i, file : QA_FILES) names[i] = file.path[path.len + 1..].copy(allocator);
    return names;
}

<*
 @param [&in] files
 @return? platform::FILE_NOT_FOUND
*>
fn char[]? try_read_qa_file(platform::FileSystem* files, Allocator allocator, String path)
{
    foreach (file : QA_FILES)
    {
        if (file.path == path) return (char[])file.data.copy(allocator);
    }
    return platform::FILE_NOT_FOUND~;
}

<*
 @param [&inout] self
 @param [&in] app
 @param [in] sender
 @param [&in] evt
*>
fn void Qa.on_event(&self, app::Application* app, void* sender, events::Event* evt) @dynamic
{
    self.events_heard++;
    switch (evt.code)
    {
        case WINDOW_RESIZED:
            app.log.info("QA heard %s: %d x %d", evt.code, evt.data.resize.size.width, evt.data.resize.size.height);
        case INPUT_PRESSED:
        case INPUT_RELEASED:
            app.log.info("QA heard %s: key %s, button %s", evt.code, evt.data.press.key, evt.data.press.button);
        case INPUT_DEVICE_CONNECTED:
        case INPUT_DEVICE_DISCONNECTED:
            app.log.info("QA heard %s: %s", evt.code, evt.data.device.kind);
        case INPUT_MOUSE_MOVED:
            // Trace: the mouse fires many of these a frame.
            events::MouseMove move = evt.data.move;
            app.log.trace(
                "QA heard %s: %.1f, %.1f (moved %.1f, %.1f)",
                evt.code,
                move.x,
                move.y,
                move.delta_x,
                move.delta_y
            );
        default:
            app.log.info("QA heard %s (%d)", evt.code, evt.code.ordinal);
    }
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Qa.on_update(&self, app::Application* app, chrono::Millis dt) @dynamic
{
    if (self.updates == 0)
    {
        app.log.info("QA heard the first on_update, dt %f ms.", dt);
        app.log.info("QA has a window of the system %s.", app.window.native.system);
    }

    self.updates++;
    self.count_entities(app);
    self.stats_timer += dt;
    if (self.stats_timer < 1000) return;
    app.log.info("QA memory usage: %d bytes", app.memory.usage.total.live());
    app.log.info("QA frame rate: %.1f FPS", app.frame.rate());
    self.stats_timer = 0;
}

<*
 Adds a frame to each `Counter`, and deletes the entity whose counter starts at 0.

 @param [&inout] self
 @param [&inout] app
*>
fn void Qa.count_entities(&self, app::Application* app)
{
    self.entities_seen = 0;
    app.world.@each(Counted; ecs::Entity entity, Counted it)
    {
        if (!it.counter.frames)
        {
            app.world.delete(entity);
        }
        else
        {
            it.counter.frames++;
            self.entities_seen++;
        }
    };
}

<*
 @param [&inout] self
 @param [&in] app
*>
fn void Qa.on_fixed_update(&self, app::Application* app, chrono::Millis fixed_dt) @dynamic => self.fixed_updates++;

<*
 @param [&in] self
 @param [&in] app
*>
fn void Qa.on_exit(&self, app::Application* app) @dynamic
{
    app.log.info(
        "QA heard on_exit after %d updates, %d fixed updates and %d events.",
        self.updates,
        self.fixed_updates,
        self.events_heard
    );
    app.log.info(
        "QA saw %d allocations and %d frees through its own allocator.",
        self.counting.allocs,
        self.counting.frees
    );
    debug::@assert_true(&app.log, self.updates > 0, "the loop never reached on_update");
    debug::@assert_true(
        &app.log,
        app.headless || self.events_heard > 0,
        "the platform's events never reached on_event"
    );
    debug::@assert_true(
        &app.log,
        !app.gems.find("flecs") || self.entities_seen == QA_ENTITIES,
        "the world has %d entities and not %d",
        self.entities_seen,
        QA_ENTITIES
    );
    debug::@assert_true(
        &app.log,
        self.counting.allocs > 0,
        "the engine never allocated through the allocator of the config"
    );
}
