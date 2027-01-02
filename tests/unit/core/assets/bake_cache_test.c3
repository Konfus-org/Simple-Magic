<* Tests of the cache of the baked assets: when an entry counts, and which assets a change of a file loads again. *>
module magic::tests::assets::bake_cache;
import std::collections::list, magic, magic::tests::support;
import magic::assets @public, magic::tests::assets;

// --- Constants and faults ---

const String FOLDER = "Assets";

const assets::Handle{Poem} POEM = { 1 };

const platform::FileSystemApi DISK = {
    .delete_file = fn(files, path) => ((Disk*)files.backend).remove(path),
    .has_file = fn(files, path)
    {
        foreach (file : ((Disk*)files.backend).files) if (file.path == path) return true;
        return false;
    },
    .has_dir = fn(files, path) => path == FOLDER,
    .create_dir = fn(files, path) => true,
    .read_dir = fn(files, allocator, path, recursive)
    {
        List{String} names;
        names.init(allocator);
        foreach (file : ((Disk*)files.backend).files)
        {
            if (file.path.starts_with("Assets/")) names.push(file.path[7..].copy(allocator));
        }
        return names.array_view();
    },
    .try_read_file = fn(files, allocator, path)
    {
        foreach (file : ((Disk*)files.backend).files)
        {
            if (file.path == path) return (char[])file.text.copy(allocator);
        }
        return platform::FILE_NOT_FOUND~;
    },
    .write_file = fn(files, path, data)
    {
        Disk* disk = files.backend;
        if (disk.refused == path) return false;
        String old = disk.read(path).tcopy();
        disk.write(path, old.tconcat((String)data));
        return true;
    },
};

// --- Types ---

<* An asset that is a text. *>
struct Poem
{
    String text; // Owned.
}

<* A value with a handle. *>
struct Shelf
{
    assets::Handle{Poem} poem;
}

<* A trait of a poem. *>
struct Mood
{
    String word; // Owned.
}

struct DiskFile
{
    String path; // Owned.
    String text; // Owned.
}

<* The files of one test, with a registry that finds the assets in them. *>
struct Disk
{
    assets::Registry assets; // The first one, so that a loader finds the disk from its registry.
    List{DiskFile} files;
    platform::FileSystem system;
    support::Heard* heard; // Not owned.
    String refused; // A path that takes no data.
    DiskFile saved_in_bake; // A file that a person saves while the loader bakes. Empty for none. Not owned.
    debug::Log* log; // Not owned.
    int bakes; // How many times the loader baked a file.
}

// --- Public API ---

fn void bake_all_changes_no_file_of_a_person() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        test::eq(registry.bake_all(FOLDER), true);

        test::eq(disk.bakes, 1);
        test::eq(disk.read("Assets/a.poem"), "use line.txt");
        test::eq(disk.read("Assets/line.txt"), "one");
    };
}

fn void bake_all_puts_the_data_in_the_copy_of_the_folder() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.add_poem("deep/b", 2, "two");
        disk.write("Out/a.poem", "use line.txt");

        test::eq(registry.bake_all(FOLDER, "Out"), true);

        test::eq(disk.read("Out/a.poem"), tests::assets::baked_file("ONE"));
        test::eq(disk.read("Out/deep/b.poem"), tests::assets::baked_file("TWO"));
        test::eq(disk.read("Assets/a.poem"), "use line.txt");
    };
}

fn void a_file_that_did_not_change_comes_from_the_cache() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);

        test::eq((String)registry.try_bake(tmem, "Assets/a.poem")!!, tests::assets::baked_file("ONE"));

        test::eq(disk.bakes, 1);
    };
}

fn void a_load_uses_the_cache() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);

        test::eq(assets::try_load(registry, POEM)!!.text, "ONE");

        test::eq(disk.bakes, 1);
    };
}

fn void with_no_cache_folder_each_bake_is_new() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.cache_folder = "";
        registry.bake_all(FOLDER);

        registry.bake_all(FOLDER);

        test::eq(disk.bakes, 2);
    };
}

fn void each_thing_that_the_data_is_made_of_bakes_the_file_again() @test
{
    DiskFile[*] changes = {
        { "Assets/a.poem", "use  line.txt" },
        { "Assets/a.poem.meta", `{ "id": 2 }` },
        { "Assets/line.txt", "two" },
    };
    foreach (change : changes)
    {
        @with_disk(; Disk* disk, assets::Registry* registry)
        {
            registry.bake_all(FOLDER);
            disk.write(change.path, change.text);

            registry.bake_all(FOLDER);

            test::eq(disk.bakes, 2);
        };
    }
}

fn void a_file_that_the_data_is_not_made_of_does_not_count() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        disk.write("Assets/other.txt", "two");

        registry.bake_all(FOLDER);

        test::eq(disk.bakes, 1);
    };
}

fn void a_new_version_of_the_loader_bakes_each_file_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        registry.loaders[^1].bake_version = 1;

        registry.bake_all(FOLDER);

        test::eq(disk.bakes, 2);
    };
}

fn void a_new_version_of_the_shader_compiler_bakes_only_each_shader_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_loader(
            assets::baked_loader{assets::Shader}({ "program" }, &try_read_program)
        );
        disk.write("Assets/b.program", "two");
        disk.write("Assets/b.program.meta", `{ "id": 2 }`);
        registry.register("Assets/b.program");
        registry.bake_all(FOLDER);
        test::eq(disk.bakes, 2);
        graphics::ShaderCompiler compiler = { .api.version = fn(compiler) => 12 };
        registry.shader_compiler = &compiler;

        registry.bake_all(FOLDER);

        test::eq(disk.bakes, 3);
    };
}

fn void a_change_of_the_steps_of_a_type_bakes_each_file_of_the_type_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);

        // Also for a step with no version.
        registry.register_bake_step(assets::bake_step{Poem}(fn(source, poem) => {}));
        registry.bake_all(FOLDER);
        test::eq(disk.bakes, 2);

        registry.bake_steps[0].version = 1;
        registry.bake_all(FOLDER);
        test::eq(disk.bakes, 3);
    };
}

fn void a_step_of_a_different_type_bakes_no_file_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        registry.register_bake_step(assets::bake_step{Shelf}(fn(source, shelf) => {}, 7));

        registry.bake_all(FOLDER);

        test::eq(disk.bakes, 1);
    };
}

fn void a_mistake_in_one_file_changes_no_file_and_each_mistake_is_in_the_log() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.add_poem("b", 2, "bad");
        disk.add_poem("deep/c", 3, "bad");
        disk.write("Out/a.poem", "use line.txt");

        test::eq(registry.bake_all(FOLDER, "Out"), false);

        test::eq(disk.read("Out/a.poem"), "use line.txt");
        test::eq(disk.heard.count("Assets/b.poem:1: It is bad."), 1);
        test::eq(disk.heard.count("Assets/deep/c.poem:1: It is bad."), 1);
        test::eq(disk.bakes, 3);
    };
}

fn void a_file_with_a_mistake_is_not_in_the_cache() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/line.txt", "bad");
        test::eq(registry.bake_all(FOLDER), false);

        test::eq(registry.bake_all(FOLDER), false);

        test::eq(disk.heard.count("It is bad."), 2);
    };
}

fn void a_copy_that_does_not_take_the_data_fails() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.refused = "Out/a.poem";

        test::eq(registry.bake_all(FOLDER, "Out"), false);

        test::eq(disk.heard.count("Cannot write 'Out/a.poem'."), 1);
    };
}

fn void a_cache_that_does_not_take_the_data_gives_a_warning() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        disk.refused = disk.entry().path.tcopy();
        disk.write("Assets/line.txt", "two");

        test::eq((String)registry.try_bake(tmem, "Assets/a.poem")!!, tests::assets::baked_file("TWO"));

        test::eq(disk.heard.count("The cache did not take 'Assets/a.poem'."), 1);
    };
}

fn void an_entry_whose_write_stopped_part_way_does_not_count() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        String whole = disk.entry().text.tcopy();

        for (sz i = 0; i < whole.len; i++)
        {
            disk.write(disk.entry().path.tcopy(), whole[:i]);
            test::eq((String)registry.try_bake(tmem, "Assets/a.poem")!!, tests::assets::baked_file("ONE"));
        }

        test::eq(disk.bakes, (int)whole.len + 1);
    };
}

fn void an_entry_that_two_apps_wrote_together_does_not_count() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        String text = disk.entry().text;
        disk.write(disk.entry().path.tcopy(), text.tconcat(text));

        test::eq((String)registry.try_bake(tmem, "Assets/a.poem")!!, tests::assets::baked_file("ONE"));

        test::eq(disk.bakes, 2);
    };
}

fn void an_entry_of_a_different_file_does_not_count() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        String other = disk.entry().text.tcopy();
        String path = disk.entry().path.tcopy();
        disk.add_poem("b", 2, "two");
        registry.try_bake(tmem, "Assets/b.poem")!!;

        // As if the two paths had the same hash.
        foreach (&file : disk.files)
        {
            if (file.path.starts_with("Cache/") && file.path != path) disk.write(file.path.tcopy(), other);
        }

        test::eq((String)registry.try_bake(tmem, "Assets/b.poem")!!, tests::assets::baked_file("TWO"));
    };
}

fn void a_file_can_need_one_that_is_baked_too() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.add_poem("b", 2, "use a.poem");

        test::eq((String)registry.try_bake(tmem, "Assets/b.poem")!!, tests::assets::baked_file("USE LINE.TXT"));
    };
}

fn void a_change_of_an_included_file_loads_the_asset_again() @test
{
    bool[*] is_cached_cases = { false, true };
    foreach (is_cached : is_cached_cases)
    {
        @with_disk(; Disk* disk, assets::Registry* registry)
        {
            if (is_cached) registry.bake_all(FOLDER);
            assets::try_load(registry, POEM)!!;
            disk.write("Assets/line.txt", "two");

            registry.update("Assets/line.txt", CHANGED);

            test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
        };
    }
}

fn void an_included_file_can_be_in_a_folder_above() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/a.poem", "use deep/../line.txt");
        disk.write("Assets/deep/../line.txt", "one");
        assets::try_load(registry, POEM)!!;
        disk.write("Assets/deep/../line.txt", "two");

        registry.update("Assets/line.txt", CHANGED);

        test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
    };
}

fn void a_plain_path_keeps_the_folders_above_the_first() @test => @pool()
{
    test::eq(assets::plain_path("../../a/b/../c.txt"), "../../a/c.txt");
    test::eq(assets::plain_path("a/b/../../c.txt"), "c.txt");
    test::eq(assets::plain_path("a/b.txt"), "a/b.txt");
    test::eq(assets::plain_path("a/./b.txt"), "a/b.txt");
}

fn void an_included_file_with_a_mistake_loads_the_asset_after_the_repair() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        assets::try_load(registry, POEM)!!;
        disk.write("Assets/line.txt", "bad");
        registry.update("Assets/line.txt", CHANGED);
        test::eq(assets::try_get(registry, POEM)!!.text, "ONE");
        disk.write("Assets/line.txt", "two");

        registry.update("Assets/line.txt", CHANGED);

        test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
    };
}

fn void a_save_during_a_bake_does_not_give_the_old_data_to_the_cache() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.saved_in_bake = { "Assets/line.txt", "two" };
        assets::try_load(registry, POEM)!!;
        test::eq(assets::try_get(registry, POEM)!!.text, "ONE");

        registry.update("Assets/line.txt", CHANGED);

        test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
    };
}

fn void an_asset_whose_first_load_failed_loads_after_the_repair_of_an_included_file() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/line.txt", "bad");
        Shelf shelf = { .poem = POEM };
        assets::load(registry, &shelf);
        defer assets::unload(registry, &shelf);
        test::@error(assets::try_get(registry, POEM), assets::NOT_LOADED);
        disk.write("Assets/line.txt", "two");

        registry.update("Assets/line.txt", CHANGED);

        // `update` made the asset, and not this call.
        int bakes = disk.bakes;
        test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
        test::eq(disk.bakes, bakes);
    };
}

fn void a_file_that_the_asset_no_longer_includes_loads_nothing_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        assets::try_load(registry, POEM)!!;
        disk.write("Assets/a.poem", "alone");
        registry.update("Assets/a.poem", CHANGED);
        ulong before = assets::try_version(registry, POEM)!!;
        disk.write("Assets/line.txt", "two");

        registry.update("Assets/line.txt", CHANGED);

        test::eq(assets::try_version(registry, POEM)!!, before);
    };
}

fn void an_app_that_starts_from_the_cache_loads_an_asset_again_after_a_change_of_an_included_file() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all(FOLDER);
        registry.free(); // A new app has only what is on the disk.
        disk.open();
        assets::try_load(registry, POEM)!!;
        test::eq(disk.bakes, 1);
        disk.write("Assets/line.txt", "two");

        registry.update("Assets/line.txt", CHANGED);

        test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
    };
}

fn void a_change_of_a_file_that_no_asset_includes_loads_nothing_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        assets::try_load(registry, POEM)!!;
        ulong before = assets::try_version(registry, POEM)!!;

        registry.update("Assets/other.txt", CHANGED);

        test::eq(assets::try_version(registry, POEM)!!, before);
    };
}

fn void a_change_of_the_asset_itself_loads_it_one_time() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        assets::try_load(registry, POEM)!!;
        disk.write("Assets/a.poem", "two");

        registry.update("Assets/a.poem", CHANGED);

        test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
        test::eq(disk.bakes, 2);
        test::eq(disk.heard.count("Asset file 'Assets/a.poem' changed."), 1);
    };
}

<* The watch gives a change only after the file is quiet, so an asset can load before. *>
fn void a_bake_uses_the_trait_that_is_in_the_file_now() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/a.poem.meta", `{ "id": 1, "Mood": { "word": "old" } }`);
        registry.register_trait(assets::trait_type{Mood}());
        registry.register_bake_step(assets::bake_step{Poem}(&try_use_mood));
        assets::try_load(registry, POEM)!!;
        assets::try_get_trait{Mood}(registry, POEM)!!;
        assets::unload(registry, POEM);
        disk.write("Assets/a.poem.meta", `{ "id": 1, "Mood": { "word": "new" } }`);

        test::eq(assets::try_load(registry, POEM)!!.text, "new");

        registry.update("Assets/a.poem.meta", CHANGED);
        test::eq(assets::try_get(registry, POEM)!!.text, "new"); // The cache did not get the old one.
    };
}

// --- Private API ---

<*
 @param [&in] source
 @param [&inout] poem
*>
fn Poem[]? try_use_mood(assets::Source* source, Poem* poem) => @pool()
{
    Mood mood = assets::try_read_trait{Mood}(source)!;
    poem.text.free(source.registry.allocator);
    poem.text = mood.word.copy(source.registry.allocator);
    return {};
}

<* Runs the body with a poem that uses a file, and with a loader that bakes it. *>
macro @with_disk(; @body(Disk* disk, assets::Registry* registry))
{
    support::@with_heard_log(; debug::Log* log, support::Heard* heard)
    {
        Disk disk;
        disk.files.init(mem);
        disk.heard = heard;
        disk.system = { .api = DISK, .backend = &disk };
        disk.write("Assets/a.poem", "use line.txt");
        disk.write("Assets/a.poem.meta", `{ "id": 1 }`);
        disk.write("Assets/line.txt", "one");
        disk.log = log;
        disk.open();
        defer disk.free();
        @body(&disk, &disk.assets);
    };
}

<*
 @param [&in] source
 @param [&inout] poem
*>
fn void? try_read_poem(assets::Source* source, Poem* poem)
{
    poem.text = (String)try_read_words(source)!;
}

<*
 @param [&in] source
 @param [&inout] shader
*>
fn void? try_read_program(assets::Source* source, assets::Shader* shader)
{
    shader.code = try_read_words(source)!;
}

<*
 Gives the only entry of the cache.

 @param [&in] self
*>
fn DiskFile* Disk.entry(&self)
{
    foreach (&file : self.files) if (file.path.starts_with("Cache/")) return file;
    return null;
}

<*
 Gives the text of the file that the source names, in upper case.

 @param [&in] source
 @return "from the allocator of the registry"
*>
fn char[]? try_read_words(assets::Source* source)
{
    platform::FileSystem* files = source.registry.files;
    String text = ((String)source.data).trim();
    if (text.starts_with("use ")) text = files.try_read_text(tmem, string::tformat("Assets/%s", text[4..].trim()))!;
    if (text.starts_with("from ")) text = files.try_read_text(tmem, text[5..])!;
    Disk* disk = disk_of(source);
    disk.bakes++;
    if (disk.saved_in_bake.path) disk.write(disk.saved_in_bake.path, disk.saved_in_bake.text);
    if (text == "bad")
    {
        source.registry.log.error("%s:1: It is bad.", source.path);
        return NOT_FOUND~;
    }
    return (char[])text.to_upper_copy(source.registry.allocator);
}

<* @param [&in] source *>
fn Disk* disk_of(assets::Source* source) => (Disk*)source.registry;

<* @param [&inout] self *>
fn void Disk.open(&self)
{
    self.assets.init(mem, &self.system, self.log, FOLDER, cache_folder: "Cache");
    self.assets.register_loader(assets::baked_loader{Poem}({ "poem" }, &try_read_poem));
}

<* @param [&inout] self *>
fn void Disk.add_poem(&self, String name, uint id, String text) => @pool()
{
    self.write(string::tformat("Assets/%s.poem", name), text);
    self.write(string::tformat("Assets/%s.poem.meta", name), string::tformat(`{ "id": %d }`, id));
    self.assets.register(string::tformat("Assets/%s.poem", name));
}

<* @param [&inout] self *>
fn void Disk.write(&self, String path, String text)
{
    self.remove(path);
    self.files.push({ path.copy(mem), text.copy(mem) });
}

<*
 @param [&in] self
 @return "empty if there is no such file; valid until the file changes"
*>
fn String Disk.read(&self, String path)
{
    foreach (file : self.files) if (file.path == path) return file.text;
    return "";
}

<* @param [&inout] self *>
fn bool Disk.remove(&self, String path)
{
    foreach (i, file : self.files)
    {
        if (file.path != path) continue;
        file.path.free(mem);
        file.text.free(mem);
        self.files.remove_at(i);
        return true;
    }
    return false;
}

<* @param [&inout] self *>
fn void Disk.free(&self)
{
    self.assets.free();
    foreach (file : self.files)
    {
        file.path.free(mem);
        file.text.free(mem);
    }
    self.files.free();
}
