<* The fake log and the fake machine that the unit tests share, so that no test uses a disk, a window or a library. *>
module magic::tests::support;
import std::collections::list, magic, magic::ecs::components;

// --- Constants and faults ---

const String GEM_FOLDER = "Gems";

const String ASSET_FOLDER = "Assets";

<* How many draws the fake renderer keeps. *>
const usz MAX_DRAWS = 16;

const usz MAX_LIBRARIES = 12;

const usz MAX_FILES = 24;

<* The folder of the baked files, in which a `Machine` keeps what an app writes. *>
const String BAKED_FOLDER = "Baked/";

<* A command line with no options. *>
const String[] NO_OPTIONS = { "app" };

const platform::WindowApi WINDOW = {
    .open = &open_window,
    .close = fn(w) => (void)machine_of(w).did("close_window"),
    .pump = fn(w) => machine_of(w).running,
    .apply = fn(w) => machine_of(w).did("apply_window"),
};

const platform::InputApi INPUT = {
    .read = fn(i, out) { *out = machine_of(i).input; },
};

const platform::ClockApi CLOCK = {
    .sleep = fn(c, ms) => (void)machine_of(c).did("sleep %s", ms),
    .timestamp = &timestamp,
    .datetime = fn(c) => {
        .year = 2024, .month = 2, .day = 29, .hour = 13, .minute = 14, .second = 15, .millisecond = 16
    },
};

const platform::FileSystemApi FILES = {
    .copy_file = fn(f, from, to) => machine_of(f).did("copy_file %s %s", from, to),
    .delete_file = &delete_file,
    .move_file = fn(f, from, to) => machine_of(f).did("move_file %s %s", from, to),
    .has_file = &has_file,
    .has_dir = fn(f, path) => machine_of(f).did("has_dir %s", path) && !path.contains("."),
    .create_dir = fn(f, path) => machine_of(f).did("create_dir %s", path),
    .delete_dir = fn(f, path) => machine_of(f).did("delete_dir %s", path),
    .modified_time = &modified_time,
    .read_dir = &read_dir,
    .stat_dir = &stat_dir,
    .try_read_file = &try_read_file,
    .write_file = &write_file,
};

const platform::ThreadsApi THREADS = {
    .try_start = fn(t, thread) {
        (void)machine_of(t).did("start_thread");
        thread.run(thread.data); // Here and not on a thread, so that each test run is the same.
    },
    .try_join = fn(t, thread) => (void)machine_of(t).did("join_thread"),
};

const platform::LibrariesApi LIBRARIES = {
    .try_open = &try_open_library,
    .close = fn(l, library) => (void)machine_of(l).did("close_library %s", ((FakeLibrary*)library).file),
    .find_symbol = fn(l, library, name) => (void*)((FakeLibrary*)library).describe,
};

<* A gem that bakes shaders. The code is the number of the compile, as long as nothing sets `shader_error`. *>
const FakeLibrary SHADER_GEM = { .file = "shaders" +++ platform::LIBRARY_EXT, .describe = &describe_shader_gem };

<* Each upload gets the next number, so that a line of `calls` can name it. *>
const graphics::Api RENDERER = {
    .init = fn(r, backend, window) => ((Machine*)r.backend).did("init %s", backend),
    .shutdown = fn(r) => (void)((Machine*)r.backend).did("shutdown"),
    .upload_mesh = fn(r, model) => (graphics::Mesh)upload(r, "mesh"),
    .drop_mesh = fn(r, mesh) => (void)((Machine*)r.backend).did("drop_mesh %d", (uptr)mesh),
    .upload_texture = fn(r, texture, is_color) => (graphics::Texture)upload(r, is_color ? "colors" : "normals"),
    .make_texture = fn(r, width, height)
    {
        ((Machine*)r.backend).did("make_texture %d x %d", width, height);
        return (graphics::Texture)upload(r, "target");
    },
    .drop_texture = fn(r, texture) => (void)((Machine*)r.backend).did("drop_texture %d", (uptr)texture),
    .upload_shader = fn(r, id, shader) => (graphics::Shader)upload(r, "shader"),
    .drop_shader = fn(r, shader) => (void)((Machine*)r.backend).did("drop_shader %d", (uptr)shader),
    .begin_frame = fn(r, window) => ((Machine*)r.backend).did("begin_frame") && !((Machine*)r.backend).skips_frames,
    .begin_scene = fn(r)
    {
        Machine* machine = r.backend;
        machine.updates_at_draw = machine.updates;
        machine.did("begin_scene");
    },
    .add_sun = fn(r, rotation, color, intensity)
    {
        ((Machine*)r.backend).sun_rotation = rotation;
        ((Machine*)r.backend).did("add_sun %.0f", intensity);
    },
    .add_point_light = fn(r, position, color, intensity, range)
    {
        ((Machine*)r.backend).did("add_point_light %.0f at %.0f to %.0f", intensity, position.x, range);
    },
    .add_spot_light = fn(r, position, rotation, color, intensity, range, angle)
    {
        ((Machine*)r.backend).spot_rotation = rotation;
        ((Machine*)r.backend).did("add_spot_light %.0f at %.0f to %.0f of %.0f", intensity, position.x, range, angle);
    },
    .draw = &draw,
    .end_scene = fn(r) => (void)((Machine*)r.backend).did("end_scene"),
    .begin_view = fn(r, view, target)
    {
        ((Machine*)r.backend).view = *view;
        ((Machine*)r.backend).did("begin_view at %.0f in %d", view.position.x, (uptr)target);
    },
    .end_view = fn(r) => (void)((Machine*)r.backend).did("end_view"),
    .present = fn(r) => (void)((Machine*)r.backend).did("present"),
};

// --- Types ---

<* Lines kept for a test to look at: what a log heard, or what a `Machine` was asked to do. *>
struct Heard (debug::LogSink)
{
    List{String} messages;
    sz problems; // How many lines were a warning or worse.
}

<* The heap, counting the blocks it has out. *>
struct Backing (Allocator)
{
    sz acquired;
    sz live;
    sz released_aligned; // How many blocks were released as aligned ones.
}

<* A library in the gem folder of a `Machine`, which is not on a disk. *>
struct FakeLibrary
{
    String file; // Its name in the gem folder.
    Describe describe; // Its `mg_gem_describe`; null for a library that is no gem.
    chrono::Nanos stamp; // Its file's modification stamp; 0 for a file that is gone.
}

<* A file in the asset folder of a `Machine`, which is not on a disk. *>
struct FakeFile
{
    String name; // Its path in the asset folder.
    String text;
}

<* The fake platform, renderer and gem folder of one test, which is also the program that the app runs. *>
struct Machine (app::Hooks)
{
    // Each test makes its own machine, so the tests can run at the same time.
    Heard heard; // Every line the app logged.
    Heard calls; // What the platform and renderer were asked to do.
    FakeLibrary[MAX_LIBRARIES] libraries;
    FakeFile[MAX_FILES] files; // What is in its asset folder.
    chrono::Nanos[MAX_FILES] file_stamps; // The modification stamp of each one of `files`; 0 for a file that is gone.
    List{FakeFile} baked; // What the app wrote in `BAKED_FOLDER`, by path. Owned.
    Backing backing; // Everything the app allocates comes from here.

    chrono::Millis now;
    chrono::Millis tick; // How far the clock moves on each time it is read.
    platform::InputState input; // What the platform reads as the input of a frame.
    bool refuses; // If set, the platform answers false to everything it can.
    bool running; // What pump answers: unset, the app exits on its first frame.
    bool skips_frames; // If set, the renderer begins no frame.
    bool has_no_uploads; // If set, each upload gives null.
    uint uploads; // The number of the last upload.
    uint compiles; // The number of the last shader that compiled.
    String shader_error; // If set, each compile gives it.
    graphics::Material[components::MAX_MATERIALS + 1] materials; // Of the last draw. Its slices are not valid later.
    components::Transform[MAX_DRAWS] drawn; // The first one of each draw, as a ring.
    usz draws;
    char layer; // Of the last draw.
    maths::Quaternion sun_rotation; // Of the last sun.
    maths::Quaternion spot_rotation; // Of the last spot light.
    graphics::View view; // The last one.

    app::Platform platform; // The fakes, which find the machine through their backend.
    app::Application* app; // The app that `fires_on_open` fires into.
    sz gems_at_init; // How many gems were loaded when on_init was heard.
    usz inits;
    usz events;
    usz events_at_init; // How many events were heard when on_init was heard.
    usz updates;
    usz updates_at_draw; // How many updates were heard at the last draw.
    usz fixed_updates;
    usz exits;
    bool warm_reload_on_init; // If set, the first on_init asks for a warm reload.
    bool loses_name_on_exit; // If set, the memory of the app name is gone after on_exit.
    bool fails_on_init; // If set, on_init puts the app in the ERROR state.
    bool fires_on_open; // If set, the window fires an event while it opens.
}

<*
 The type of the entry point of a gem.

 @param [&out] out
*>
alias Describe = fn uint(void* out, uint abi);

// --- Public API ---

<* Run the body with a log of the test's own and `heard` keeping every message written to it. *>
macro @with_heard_log(; @body(debug::Log* log, Heard* heard))
{
    Heard heard;
    heard.init();
    defer heard.free();
    debug::Log log;
    log.is_open = true; // Not `init`, so that the test does not write to the console.
    defer log.free();
    log.register_sink(&heard);
    @body(&log, &heard);
}

<* Run the body with a machine holding `libraries` and `files`. *>
macro @with_machine(FakeLibrary[] libraries = {}, FakeFile[] files = {}; @body(Machine* machine))
{
    Machine machine;
    machine.init(libraries, files);
    defer machine.free();
    @body(&machine);
}

<* Run the body with an app open on a machine holding `libraries` and `files`; the app is closed after. *>
macro @with_app(
    String[] args = NO_OPTIONS,
    FakeLibrary[] libraries = {},
    FakeFile[] files = {}; @body(app::Application* app, Machine* machine))
{
    @with_machine(libraries, files; Machine* machine)
    {
        app::Application app;
        app.open(args, machine.config());
        defer app.close();
        @body(&app, machine);
    };
}

<* @param [&out] out *>
fn uint describe_shader_gem(void* out, uint abi)
{
    return gems::describe(
        out,
        abi,
        "shaders",
        "1.0",
        "Bakes shaders",
        "The tests",
        hooks: { .on_load = fn(gem) => (void)gem.register(assets::baker{assets::Shader}(&try_compile_shader)) }
    );
}

<*
 @param [&inout] bake
 @param [&inout] shader
*>
fn void? try_compile_shader(assets::Bake* bake, assets::Shader* shader)
{
    assets::Registry* registry = bake.source.registry;
    Machine* machine = registry.files.backend;
    machine.did("compile_shader %s", bake.source.path);
    if (machine.shader_error.len)
    {
        registry.log.error("%s", machine.shader_error);
        return NOT_FOUND~;
    }
    alloc::free(registry.allocator, shader.code);
    shader.code = alloc::new_array(registry.allocator, char, 1);
    shader.code[0] = (char)++machine.compiles;
}

<*
 Run one frame at `now`, failing the test if the frame fails.

 @param [&inout] app
 @param [&inout] machine
*>
fn void frame_at(app::Application* app, Machine* machine, chrono::Millis now)
{
    machine.now = now;
    if (catch err = app.try_update())
    {
        test::@check(false, "the frame failed: %s", err);
    }
}

<*
 Fails the test if the window does not have the title of an app with this name and this frame rate.

 @param [&in] app
*>
fn void check_title(app::Application* app, String name, int rate) => @pool()
{
    test::eq(app.window.title, string::tformat("%s | %s | %d FPS", name, build::MODE, rate));
}

<* @param [&inout] self *>
fn void Heard.init(&self) => self.messages.init(mem);

<*
 @param [&inout] self
 @param [&in] line
*>
fn void Heard.write(&self, debug::Line* line) @dynamic
{
    self.add(line.message);
    if (line.level >= WARN) self.problems++;
}

<*
 Keep a copy: the log hands its sinks a message from its own @pool.

 @param [&inout] self
*>
fn void Heard.add(&self, String message) => self.messages.push(message.copy(mem));

<* @param [&inout] self *>
fn void Heard.free(&self)
{
    foreach (message : self.messages) message.free(mem);
    self.messages.free();
}

<* @param [&in] self *>
fn sz Heard.len(&self) => self.messages.len();

<*
 The message at `index`, or "" past the end.

 @param [&in] self
*>
fn String Heard.at(&self, sz index) => index >= 0 && index < self.messages.len() ? self.messages[index] : "";

<*
 How many messages contain `text`.

 @param [&in] self
*>
fn sz Heard.count(&self, String text)
{
    sz count;
    foreach (message : self.messages) if (message.contains(text)) count++;
    return count;
}

<* @param [&inout] self *>
fn void*? Backing.acquire(&self, sz size, AllocInitType init_type, sz alignment) @dynamic
{
    self.acquired++;
    self.live++;
    return mem.acquire(size, init_type, alignment);
}

<*
 @param [&inout] self
 @param [inout] ptr
*>
fn void*? Backing.resize(&self, void* ptr, sz new_size, sz alignment) @dynamic => mem.resize(ptr, new_size, alignment);

<*
 @param [&inout] self
 @param [inout] ptr
*>
fn void Backing.release(&self, void* ptr, bool aligned) @dynamic
{
    if (ptr) self.live--;
    if (ptr && aligned) self.released_aligned++;
    mem.release(ptr, aligned);
}

<*
 @param [&inout] self
 @param [in] libraries : "what is in its gem folder; with none, the app is given no gem folder"
 @param [in] files : "what is in its asset folder; with none, the app is given no asset folder"
 @require libraries.len <= MAX_LIBRARIES
 @require files.len <= MAX_FILES
*>
fn void Machine.init(&self, FakeLibrary[] libraries = {}, FakeFile[] files = {})
{
    *self = {};
    self.files[:files.len] = files[..];
    foreach (&stamp : self.file_stamps) *stamp = 1;
    self.heard.init();
    self.calls.init();
    self.baked.init(mem);
    self.platform = {
        .window = WINDOW,
        .input = INPUT,
        .clock = CLOCK,
        .files = FILES,
        .libraries = LIBRARIES,
        .threads = THREADS,
        .renderer = RENDERER,
        .entities = ecs::DEFAULTS,
        .backend = self,
    };
    foreach (i, library : libraries)
    {
        self.libraries[i] = library;
        self.libraries[i].stamp = 1;
    }
}

<* @param [&inout] self *>
fn void Machine.free(&self)
{
    self.heard.free();
    self.calls.free();
    for (sz i = self.baked.len(); i > 0; i--) self.forget_baked(self.baked[i - 1].name);
    self.baked.free();
}

<*
 The library in the gem folder as `file`; fails the test if there is none.

 @param [&inout] self
*>
fn FakeLibrary* Machine.library(&self, String file)
{
    foreach (&library : self.libraries)
    {
        if (library.file == file) return library;
    }
    test::@check(false, "the machine has no library '%s'", file);
    return &self.libraries[0];
}

<*
 Records the call.

 @param [&inout] self
 @return "the answer of the platform: false if the machine refuses"
*>
macro bool Machine.did(&self, String fmt, args...)
{
    @pool()
    {
        self.calls.add(string::tformat(fmt, ...args));
    };
    return !self.refuses;
}

<*
 The config of an app that runs on the machine.

 @param [&inout] self
*>
fn app::Config Machine.config(&self) => {
    .hooks = self,
    .dirs = {
        .root = ".",
        .gem_folder = self.libraries[0].file ? GEM_FOLDER : "",
        .asset_folder = self.files[0].name ? ASSET_FOLDER : "",
    },
    .backing = &self.backing,
    .platform = &self.platform,
};

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Machine.on_open(&self, app::Application* app) @dynamic => app.log.register_sink(&self.heard);

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Machine.on_init(&self, app::Application* app) @dynamic
{
    self.inits++;
    self.gems_at_init = app.gems.gems.len();
    self.events_at_init = self.events;
    if (self.fails_on_init) app.state = ERROR;
    if (self.warm_reload_on_init && self.inits == 1)
    {
        app.request_warm_reload("the test asked for one");
    }
}

<*
 @param [&inout] self
 @param [&inout] app
 @param [in] sender
 @param [&in] evt
*>
fn void Machine.on_event(&self, app::Application* app, void* sender, events::Event* evt) @dynamic => self.events++;

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Machine.on_update(&self, app::Application* app, chrono::Millis dt) @dynamic => self.updates++;

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Machine.on_fixed_update(&self, app::Application* app, chrono::Millis dt) @dynamic => self.fixed_updates++;

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Machine.on_exit(&self, app::Application* app) @dynamic
{
    self.exits++;
    // No memory is at this address, so a read of the name stops the test.
    if (self.loses_name_on_exit) app.name = (String)((char*)(uptr)8)[:4];
}

// --- Private API ---

module magic::tests::support @private;
import std::collections::list, magic, magic::ecs::components;

<*
 The library whose file `path` names, or a hot reload's numbered copy of it.

 @param [&inout] self
 @return? NOT_FOUND
*>
fn FakeLibrary*? Machine.try_library_at(&self, String path) => @pool()
{
    foreach (&library : self.libraries)
    {
        if (library.file && path.starts_with(string::tformat("%s/%s", GEM_FOLDER, library.file)))
        {
            return library;
        }
    }
    return NOT_FOUND~;
}

<*
 The file of the asset folder that `path` names.

 @param [&inout] self
 @return? NOT_FOUND
*>
fn FakeFile*? Machine.try_file_at(&self, String path)
{
    String name = path[ASSET_FOLDER.len + 1..];
    foreach (i, &file : self.files) if (file.name == name && self.file_stamps[i]) return file;
    return NOT_FOUND~;
}

<* Gives the machine that a part of the platform has as its backend. *>
macro Machine* machine_of(part) => (Machine*)part.backend;

<* @param [&inout] window *>
fn bool open_window(platform::Window* window)
{
    Machine* machine = window.backend;
    if (machine.fires_on_open)
    {
        machine.app.events.fire(null, (events::WindowOpened){});
    }
    return machine.did("open_window");
}

<* @param [&in] clock *>
fn chrono::Millis timestamp(platform::Clock* clock)
{
    Machine* machine = clock.backend;
    chrono::Millis now = machine.now;
    machine.now += machine.tick;
    return now;
}

<* @param [&in] files *>
fn chrono::Nanos modified_time(platform::FileSystem* files, String path)
{
    Machine* machine = files.backend;
    if (try library = machine.try_library_at(path)) return library.stamp;
    if (!path.starts_with(ASSET_FOLDER)) return 0;
    if (try file = machine.try_file_at(path)) return machine.file_stamps[(FakeFile*)file - &machine.files[0]];
    return 0;
}

<* @param [&in] files *>
fn bool has_file(platform::FileSystem* files, String path)
{
    Machine* machine = files.backend;
    if (!machine.did("has_file %s", path)) return false;
    if (path.starts_with(BAKED_FOLDER)) return @ok(machine.try_baked(path));
    return !path.starts_with(ASSET_FOLDER) || @ok(machine.try_file_at(path));
}

<*
 The files of the asset folder, or of the gem folder for a different path.

 @param [&in] files
*>
fn String[] read_dir(platform::FileSystem* files, Allocator allocator, String path, bool recursive)
{
    Machine* machine = files.backend;
    if (!machine.did("read_dir %s%s", path, recursive ? " and below" : ""))
    {
        return {};
    }
    String[] names = alloc::new_array(allocator, String, MAX_LIBRARIES + MAX_FILES);
    usz count;
    if (path == ASSET_FOLDER)
    {
        foreach (file : machine.files)
        {
            if (file.name) names[count++] = file.name.copy(allocator);
        }
        return names[:count];
    }
    foreach (library : machine.libraries)
    {
        if (library.file) names[count++] = library.file.copy(allocator);
    }
    return names[:count];
}

<* @param [&in] files *>
fn FileStat[] stat_dir(platform::FileSystem* files, Allocator allocator, String path)
{
    Machine* machine = files.backend;
    FileStat[] found = alloc::new_array(allocator, FileStat, MAX_LIBRARIES + MAX_FILES);
    usz count;
    foreach (library : machine.libraries)
    {
        if (path != GEM_FOLDER || !library.stamp) continue;
        found[count++] = { library.file.copy(allocator), library.stamp, false };
    }
    foreach (i, file : machine.files)
    {
        if (path != ASSET_FOLDER || !file.name || !machine.file_stamps[i]) continue;
        found[count++] = { file.name.copy(allocator), machine.file_stamps[i], false };
    }
    return found[:count];
}

<* @param [&in] files *>
fn char[]? try_read_file(platform::FileSystem* files, Allocator allocator, String path)
{
    if (!machine_of(files).did("try_read_file %s", path))
    {
        return platform::FILE_NOT_FOUND~;
    }
    if (path.starts_with(ASSET_FOLDER))
    {
        FakeFile* file = machine_of(files).try_file_at(path) ?? null;
        if (!file) return platform::FILE_NOT_FOUND~;
        return (char[])file.text.copy(allocator);
    }
    if (path.starts_with(BAKED_FOLDER))
    {
        FakeFile* baked = machine_of(files).try_baked(path) ?? null;
        if (!baked) return platform::FILE_NOT_FOUND~;
        return (char[])baked.text.copy(allocator);
    }
    return (char[])string::format(allocator, "the text of %s", path);
}

<*
 As on a disk, a write goes to the end of the file.

 @param [&inout] files
 @param [in] data
*>
fn bool write_file(platform::FileSystem* files, String path, char[] data)
{
    Machine* machine = files.backend;
    if (!machine.did("write_file %s %s", path, (String)data)) return false;
    if (!path.starts_with(BAKED_FOLDER)) return true;
    if (try file = machine.try_baked(path))
    {
        String old = file.text;
        file.text = old.concat(mem, (String)data);
        old.free(mem);
        return true;
    }
    machine.baked.push({ path.copy(mem), ((String)data).copy(mem) });
    return true;
}

<* @param [&inout] files *>
fn bool delete_file(platform::FileSystem* files, String path)
{
    Machine* machine = files.backend;
    if (!machine.did("delete_file %s", path)) return false;
    machine.forget_baked(path);
    return true;
}

<*
 @param [&inout] self
 @return? NOT_FOUND
*>
fn FakeFile*? Machine.try_baked(&self, String path)
{
    foreach (&file : self.baked) if (file.name == path) return file;
    return NOT_FOUND~;
}

<* @param [&inout] self *>
fn void Machine.forget_baked(&self, String path)
{
    foreach (i, file : self.baked)
    {
        if (file.name != path) continue;
        self.baked.remove_at(i);
        file.name.free(mem);
        file.text.free(mem);
        return;
    }
}

<* @param [&in] libraries *>
fn void*? try_open_library(platform::Libraries* libraries, String path)
{
    Machine* machine = libraries.backend;
    FakeLibrary*? library = machine.try_library_at(path);
    if (catch library) return platform::LIBRARY_NOT_OPENED~;
    machine.did("try_open_library %s", library.file);
    if (!library.stamp) return platform::LIBRARY_NOT_OPENED~;
    return library;
}

<*
 @param [&inout] renderer
 @return "the number of the upload, or null"
*>
fn void* upload(graphics::Renderer* renderer, String what)
{
    Machine* machine = renderer.backend;
    machine.did("upload %s", what);
    return machine.has_no_uploads ? null : (void*)(uptr)++machine.uploads;
}

<*
 @param [&inout] renderer
 @param [in] materials
 @param [in] transforms
*>
fn void draw(
    graphics::Renderer* renderer,
    graphics::Mesh mesh,
    graphics::Material[] materials,
    components::Transform[] transforms,
    char layer
)
{
    Machine* machine = renderer.backend;
    machine.layer = layer;
    machine.materials[:materials.len] = materials[..];
    machine.drawn[machine.draws++ % MAX_DRAWS] = transforms[0];
    machine.did("draw %d with %d, %d times", (uptr)mesh, materials[0].id, transforms.len);
}
