<* Tests of the baker: which files it writes, when it bakes again, and which assets a change of a file loads again. *>
module magic::tests::assets::baker;
import std::collections::list, magic, magic::tests::support;
import magic::assets @public, magic::tests::assets;

// --- Constants and faults ---

const String FOLDER = "Assets";

const assets::Handle{Poem} POEM = { 1 };

<* What the last bake of the poem is made of. *>
const String RECORD = "Baked/a.poem.baked";

const platform::FileSystemApi DISK = {
    .delete_file = fn(files, path) => ((Disk*)files.backend).remove(path),
    .has_file = fn(files, path)
    {
        foreach (file : ((Disk*)files.backend).files) if (file.path == path) return true;
        return false;
    },
    .has_dir = fn(files, path) => path == FOLDER || path == "Out",
    .create_dir = fn(files, path) => true,
    .copy_file = fn(files, from, to)
    {
        Disk* disk = files.backend;
        if (disk.refused == to) return false;
        disk.write(to, disk.read(from).tcopy());
        return true;
    },
    .read_dir = fn(files, allocator, path, recursive)
    {
        List{String} names;
        names.init(allocator);
        foreach (file : ((Disk*)files.backend).files)
        {
            if (!file.path.starts_with(path)) continue;
            names.push(file.path[path.len + 1..].copy(allocator));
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
        if (path == "Baked/a.poem.poem") disk.had_record = disk.read(RECORD).len > 0;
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

<* A trait that names the poems that a baker added. *>
struct Parts
{
    assets::Handle{Poem} first;
    assets::Handle{Poem} second;
}

<* A trait with a number. *>
struct Size
{
    float width;
}

<* A trait of a poem. *>
struct Mood
{
    String word; // Owned.
}

struct Box <Inside>
{
    Inside inside;
}

alias SizeBox = Box{Size};

struct DiskFile
{
    String path; // Owned.
    String text; // Owned.
}

<* The files of one test, with a registry that finds the assets in them. *>
struct Disk
{
    assets::Registry assets; // The first one, so that a serializer finds the disk from its registry.
    List{DiskFile} files;
    platform::FileSystem system;
    support::Heard* heard; // Not owned.
    String refused; // A path that takes no data.
    bool had_record; // True if the record was there while the baker wrote the poem.
    DiskFile saved_in_bake; // A file that a person saves while the asset bakes. Empty for none. Not owned.
    debug::Log* log; // Not owned.
    int bakes; // How many times an asset baked.
}

// --- Public API ---

fn void bake_all_changes_no_file_of_a_person() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        test::eq(registry.bake_all(""), true);

        test::eq(disk.bakes, 1);
        test::eq(disk.read("Assets/a.poem"), "use line.txt");
        test::eq(disk.read("Assets/line.txt"), "one");
    };
}

fn void a_baked_asset_is_a_normal_file_with_a_meta_file() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/a.poem.meta", `{ "id": 1, "a\"note": [2, "b"] }`);

        test::eq(assets::bake(registry, "Assets/a.poem")!!, "Baked/a.poem.poem");

        test::eq(disk.read("Baked/a.poem.poem"), "ONE");
        test::eq(disk.read("Baked/a.poem.poem.meta"), `{ "id": 1, "a\"note": [2, "b"] }` +++ "\n");
    };
}

fn void the_type_of_the_handle_says_which_baker_bakes_the_file() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        // The last one that can read the file, so that the extension alone would give the wrong type.
        registry.register_serializer(assets::serializer{Shelf}({ "poem" }, fn(source, shelf) {}));

        test::eq(assets::try_load(registry, POEM)!!.text, "ONE");
    };
}

fn void an_asset_of_a_type_with_no_baker_does_not_bake() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.unregister_baker(upper_baker());

        test::eq(assets::bake(registry, "Assets/a.poem")!!, "Assets/a.poem");
        test::eq(assets::bake(registry, "Assets/line.txt")!!, "Assets/line.txt"); // It is no asset.

        test::eq(disk.read("Baked/a.poem.poem"), "");
        test::eq(assets::try_load(registry, POEM)!!.text, "use line.txt");
    };
}

fn void bake_all_puts_the_baked_files_in_the_copy_of_the_folder() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.add_poem("deep/b", 2, "two");
        disk.write("Out/a.poem", "use line.txt");
        disk.write("Out/a.poem.meta", "mine");
        disk.write("Out/line.txt", "one");

        test::eq(registry.bake_all("Out"), true);

        test::eq(disk.read("Out/a.poem.poem"), "ONE");
        test::eq(disk.read("Out/a.poem.poem.meta"), disk.read("Baked/a.poem.poem.meta"));
        test::eq(disk.read("Out/deep/b.poem.poem"), "TWO");
        test::eq(disk.read("Out/a.poem"), "");
        test::eq(disk.read("Out/a.poem.meta"), "");
        test::eq(disk.read("Out/line.txt"), "one");
        test::eq(disk.read("Assets/a.poem"), "use line.txt");
    };
}

fn void bake_all_puts_each_added_asset_in_the_copy() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_baker(assets::baker{Poem}(&try_add_two));

        test::eq(registry.bake_all("Out"), true);

        test::eq(disk.read("Out/a.poem.1.poem"), "ONE 1");
        test::eq(disk.read("Out/a.poem.2.poem"), "ONE 2");
        test::eq(disk.read("Out/a.poem.2.poem.meta"), disk.read("Baked/a.poem.2.poem.meta"));
    };
}

fn void bake_all_leaves_out_an_asset_that_a_baker_no_longer_adds() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        registry.bake_all("");
        disk.write("Assets/a.poem", "short");

        test::eq(registry.bake_all("Out"), true);

        test::eq(disk.read("Out/a.poem.1.poem"), "SHORT 1");
        test::eq(disk.read("Out/a.poem.2.poem"), "");
    };
}

fn void bake_all_keeps_a_baked_file_with_the_name_of_a_different_asset() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.add_poem("a.poem", 2, "two");
        disk.write("Out/a.poem", "use line.txt");
        disk.write("Out/a.poem.poem", "two");

        test::eq(registry.bake_all("Out"), true);

        test::eq(disk.read("Out/a.poem.poem"), "ONE");
        test::eq(disk.read("Out/a.poem.poem.poem"), "TWO");
    };
}

fn void bake_all_leaves_an_asset_that_does_not_bake_in_the_copy() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/b.shelf", "shelf");
        disk.write("Assets/b.shelf.meta", `{ "id": 2 }`);
        registry.register("Assets/b.shelf");
        disk.write("Out/b.shelf", "shelf");
        disk.write("Out/b.shelf.meta", `{ "id": 2 }`);

        test::eq(registry.bake_all("Out"), true);

        test::eq(disk.read("Out/b.shelf"), "shelf");
        test::eq(disk.read("Out/b.shelf.meta"), `{ "id": 2 }`);
    };
}

fn void bake_all_refuses_the_folder_of_the_assets() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        test::eq(registry.bake_all(FOLDER), false);

        test::eq(disk.heard.count("'Assets' is the folder of the assets"), 1);
        test::eq(disk.read("Assets/a.poem"), "use line.txt");
        test::eq(disk.read("Assets/magic.probe"), "");
    };
}

<* A release finds the files as normal assets, with no baker and no bake. *>
fn void a_release_loads_the_baked_files() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        registry.bake_all("Out");
        registry.free();
        registry.init(mem, &disk.system, disk.log, "Out");
        registry.register_serializer(poem_serializer());
        registry.register_trait(assets::trait_type{Parts}());

        test::eq(assets::try_load(registry, POEM)!!.text, "ONE");
        test::eq(assets::try_load(registry, registry.try_get_trait(POEM, Parts)!!.second)!!.text, "ONE 2");
        test::eq(disk.bakes, 1);
    };
}

fn void a_baker_can_add_assets_that_the_trait_names() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        assets::try_load(registry, POEM)!!;

        Parts parts = *registry.try_get_trait(POEM, Parts)!!;

        test::eq(assets::try_load(registry, parts.first)!!.text, "ONE 1");
        test::eq(assets::try_load(registry, parts.second)!!.text, "ONE 2");
        test::ne(parts.first.id, parts.second.id);
    };
}

fn void the_ids_of_the_added_assets_stay_the_same() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        assets::Handle{Poem} first = registry.try_get_trait(POEM, Parts)!!.first;
        disk.write("Assets/line.txt", "two");
        disk.add_poem("b", 2, "other");

        test::eq(registry.try_get_trait((assets::Handle{Poem}){ 2 }, Parts)!!.first.id == first.id, false);
        assets::try_load(registry, POEM)!!;
        test::eq(registry.try_get_trait(POEM, Parts)!!.first.id, first.id);
        test::eq(assets::try_load(registry, first)!!.text, "TWO 1");
    };
}

fn void an_added_asset_in_use_changes_with_the_file() @test
{
    bool[*] uses_poem_cases = { true, false };
    foreach (uses_poem : uses_poem_cases)
    {
        @with_disk(; Disk* disk, assets::Registry* registry)
        {
            registry.register_trait(assets::trait_type{Parts}());
            registry.register_baker(assets::baker{Poem}(&try_add_two));
            if (uses_poem) assets::try_load(registry, POEM)!!;
            assets::Handle{Poem} first = registry.try_get_trait(POEM, Parts)!!.first;
            assets::try_load(registry, first)!!;
            disk.write("Assets/a.poem", "new");

            registry.update("Assets/a.poem", CHANGED);

            test::eq(assets::try_get(registry, first)!!.text, "NEW 1");
        };
    }
}

fn void an_asset_that_a_baker_no_longer_adds_is_gone() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        Parts parts = *registry.try_get_trait(POEM, Parts)!!;
        assets::try_load(registry, parts.first)!!;
        assets::try_load(registry, parts.second)!!;
        disk.write("Assets/a.poem", "short");

        registry.update("Assets/a.poem", CHANGED);

        test::eq(assets::try_get(registry, parts.first)!!.text, "SHORT 1");
        test::@error(assets::try_get(registry, parts.second), assets::NOT_LOADED);
    };
}

fn void the_added_assets_go_and_come_back_with_the_file() @test
{
    bool[*] uses_poem_cases = { true, false };
    foreach (uses_poem : uses_poem_cases)
    {
        @with_disk(; Disk* disk, assets::Registry* registry)
        {
            registry.register_trait(assets::trait_type{Parts}());
            registry.register_baker(assets::baker{Poem}(&try_add_two));
            if (uses_poem) assets::try_load(registry, POEM)!!;
            assets::Handle{Poem} first = registry.try_get_trait(POEM, Parts)!!.first;
            assets::try_load(registry, first)!!;

            registry.unregister("Assets/a.poem");
            test::@error(assets::try_get(registry, first), assets::NOT_LOADED);
            registry.register("Assets/a.poem");

            test::eq(assets::try_get(registry, first)!!.text, "ONE 1");
        };
    }
}

fn void an_app_that_starts_with_baked_files_knows_the_added_assets() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        registry.bake_all("");
        registry.free();
        disk.open();
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));

        assets::Handle{Poem} first = registry.try_get_trait(POEM, Parts)!!.first;

        test::eq(assets::try_load(registry, first)!!.text, "ONE 1");
        test::eq(disk.bakes, 1);
    };
}

fn void the_baked_meta_file_has_what_a_baker_did_to_a_trait() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/a.poem.meta", `{ "id": 1, "Mood": { "word": "calm" }, "other": 2 }`);
        registry.register_trait(assets::trait_type{Mood}());
        registry.register_baker(assets::baker{Poem}(&try_change_mood));

        assets::bake(registry, "Assets/a.poem")!!;

        test::eq(
            disk.read("Baked/a.poem.poem.meta"),
            `{ "id": 1, "other": 2, "Mood": {"word":"very calm"} }` +++ "\n"
        );
        test::eq(registry.try_get_trait(POEM, Mood)!!.word, "very calm");
        test::eq(disk.read("Assets/a.poem.meta"), `{ "id": 1, "Mood": { "word": "calm" }, "other": 2 }`);
    };
}

fn void a_wrong_trait_that_no_baker_needs_stays_in_the_baked_meta_file() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/a.poem.meta", `{ "id": 1, "Mood": 5 }`);
        registry.register_trait(assets::trait_type{Mood}());
        registry.register_baker(assets::baker{Poem}(fn(bake, poem)
        {
            (void)bake.source.registry.try_get_trait(handle_of(bake), Mood);
        }));

        assets::bake(registry, "Assets/a.poem")!!;

        test::eq(disk.read("Baked/a.poem.poem.meta"), `{ "id": 1, "Mood": 5 }` +++ "\n");
    };
}

fn void a_bake_with_a_mistake_leaves_no_trait() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Mood}());
        registry.register_baker(assets::baker{Poem}(fn(bake, poem)
        {
            bake.source.registry.add_trait(handle_of(bake), Mood);
            return NOT_FOUND~;
        }));

        test::@error(assets::bake(registry, "Assets/a.poem"), assets::NOT_BAKED);

        test::eq(registry.by_id.get_ref(POEM.id)!!.traits == null, true);
    };
}

<* The serializer of a baked file reads the extension of the type, and not the one of the file of the person. *>
fn void the_baked_file_has_a_serializer_of_its_own() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/b.raw", "two");
        disk.write("Assets/b.raw.meta", `{ "id": 2 }`);
        registry.register_serializer(assets::serializer{Poem}({ "raw" }, &try_read_raw, &unload_poem));
        registry.register("Assets/b.raw");
        assets::Handle{Poem} raw = { 2 };
        test::eq(assets::try_load(registry, raw)!!.text, "RAW TWO");

        assets::Serializer loud = assets::serializer{Poem}({ "poem" }, &try_read_loud, &unload_poem);
        registry.register_serializer(loud);
        test::eq(assets::try_get(registry, raw)!!.text, "RAW TWO!");

        registry.unregister_serializer(loud);
        test::eq(assets::try_get(registry, raw)!!.text, "RAW TWO");
    };
}

fn void a_type_whose_baked_file_no_serializer_reads_does_not_bake() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/b.raw", "two");
        disk.write("Assets/b.raw.meta", `{ "id": 2 }`);
        registry.unregister_serializer(poem_serializer());
        registry.register_serializer(assets::serializer{Poem}({ "raw" }, &try_read_raw, &unload_poem));
        registry.register("Assets/b.raw");

        test::@error(assets::bake(registry, "Assets/b.raw"), assets::NOT_BAKED);

        test::eq(disk.heard.count("Cannot save 'Baked/b.raw.poem': no serializer of '"), 1);
        test::eq(disk.heard.count("can do it"), 1);
        test::eq(disk.read("Baked/b.raw.poem"), "");
    };
}

fn void a_new_version_of_the_serializer_that_saves_bakes_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/b.raw", "two");
        disk.write("Assets/b.raw.meta", `{ "id": 2 }`);
        registry.register_serializer(assets::serializer{Poem}({ "raw" }, &try_read_raw, &unload_poem));
        registry.register("Assets/b.raw");
        assets::Handle{Poem} raw = { 2 };
        assets::try_load(registry, raw)!!;
        int before = disk.bakes;

        registry.register_serializer(assets::serializer{Poem}({ "poem" }, &try_read_poem, &unload_poem, 2));
        assets::try_get(registry, raw)!!;

        test::eq(disk.bakes, before + 1);
    };
}

fn void a_type_with_a_serializer_that_cannot_save_does_not_bake() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/b.mood", "calm");
        disk.write("Assets/b.mood.meta", `{ "id": 2 }`);
        registry.register_serializer(assets::serializer{Mood}({ "mood" }, fn(source, mood) {}));
        registry.register_baker(assets::baker{Mood}(fn(bake, mood) => (void)bake.add(mood)));
        registry.register("Assets/b.mood");

        test::@error(assets::bake(registry, "Assets/b.mood"), assets::NOT_BAKED);

        test::eq(disk.heard.count("Cannot save 'Baked/b.mood.mood': no serializer of '"), 1);
    };
}

fn void an_asset_in_json_cannot_need_itself_while_it_bakes() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/a.ring", `{ "next": 9 }`);
        disk.write("Assets/a.ring.meta", `{ "id": 9 }`);
        registry.register_serializer(assets::json_serializer{assets::Ring}());
        registry.register_baker(assets::baker{assets::Ring}(fn(bake, ring) {}));
        registry.register("Assets/a.ring");

        test::@error(assets::try_load(registry, (assets::Handle{assets::Ring}){ 9 }), assets::NOT_LOADED);

        test::eq(disk.heard.count("'Assets/a.ring' did not load: it needs itself."), 1);
    };
}

<* The type has no code for its files. *>
fn void a_type_in_json_bakes_to_bytes() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/b.mood", `{ "word": "calm" }`);
        disk.write("Assets/b.mood.meta", `{ "id": 2 }`);
        registry.register_serializer(assets::json_serializer{Mood}());
        registry.register_baker(assets::baker{Mood}(fn(bake, mood)
        {
            bake.add(mood);
            mood.word.free(bake.source.registry.allocator);
            mood.word = "glad".copy(bake.source.registry.allocator);
        }));
        registry.register("Assets/b.mood");

        test::eq(assets::try_load(registry, (assets::Handle{Mood}){ 2 })!!.word, "glad");
        test::eq(assets::try_load(registry, (assets::Handle{Mood}){ assets::added_id(2, 1) })!!.word, "calm");

        test::eq(disk.read("Baked/b.mood.mood").starts_with(assets::BYTES_MARK), true);
        test::eq(disk.read("Assets/b.mood"), `{ "word": "calm" }`);
    };
}

fn void the_baked_file_of_a_generic_type_has_its_parameter_in_the_name() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/b.box{size}", `{ "inside": { "width": 2 } }`);
        disk.write("Assets/b.box{size}.meta", `{ "id": 2 }`);
        registry.register_serializer(assets::json_serializer{SizeBox}());
        registry.register_baker(assets::baker{SizeBox}(fn(bake, box) { box.inside.width *= 2; }));
        registry.register("Assets/b.box{size}");

        test::eq(assets::try_load(registry, (assets::Handle{SizeBox}){ 2 })!!.inside.width, 4f);

        test::eq(disk.read("Baked/b.box{size}.box{size}").starts_with(assets::BYTES_MARK), true);
    };
}

<* A number that is infinite has no JSON. *>
fn void a_trait_that_json_cannot_keep_is_a_mistake() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Size}());
        registry.register_baker(assets::baker{Poem}(fn(bake, poem)
        {
            bake.source.registry.add_trait(handle_of(bake), Size).width = float::inf;
        }));

        test::@error(assets::bake(registry, "Assets/a.poem"), assets::NOT_BAKED);

        test::eq(disk.heard.count("Size' of 'Assets/a.poem': json::INVALID_NUMBER"), 1);
    };
}

fn void an_asset_in_use_bakes_after_the_registration_of_a_baker() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.unregister_baker(upper_baker());
        test::eq(assets::try_load(registry, POEM)!!.text, "use line.txt");

        registry.register_baker(upper_baker());

        test::eq(assets::try_get(registry, POEM)!!.text, "ONE");
    };
}

fn void a_baker_that_comes_or_goes_changes_a_trait_that_somebody_read() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/a.poem.meta", `{ "id": 1, "Mood": { "word": "calm" } }`);
        registry.register_trait(assets::trait_type{Mood}());
        test::eq(registry.try_get_trait(POEM, Mood)!!.word, "calm");

        registry.register_baker(assets::baker{Poem}(&try_change_mood));
        test::eq(registry.try_get_trait(POEM, Mood)!!.word, "very calm");

        registry.unregister_baker(assets::baker{Poem}(&try_change_mood));
        test::eq(registry.try_get_trait(POEM, Mood)!!.word, "calm");
    };
}

<* Else a bake that a crash stops would look complete. *>
fn void no_record_is_there_while_the_baker_writes() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        assets::bake(registry, "Assets/a.poem")!!;
        test::ne(disk.read(RECORD), "");
        disk.write("Assets/line.txt", "two");

        assets::bake(registry, "Assets/a.poem")!!;

        test::eq(disk.read("Baked/a.poem.poem"), "TWO");
        test::eq(disk.had_record, false);
    };
}

fn void a_load_with_no_bake_leaves_the_added_assets_as_they_are() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        assets::Handle{Poem} first = registry.try_get_trait(POEM, Parts)!!.first;
        assets::try_load(registry, first)!!;
        ulong before = assets::try_version(registry, first)!!;

        assets::try_load(registry, POEM)!!;

        test::eq(assets::try_version(registry, first)!!, before);
    };
}

<* The bake of a different asset in a baker must not end the list of the files that this one is made of. *>
fn void a_file_that_a_baker_reads_after_it_loads_an_asset_counts() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.add_poem("b", 2, "two");
        disk.write("Assets/late.txt", "late");
        registry.register_baker(assets::baker{Poem}(&try_read_late));
        test::eq(assets::try_load(registry, POEM)!!.text, "late");
        disk.write("Assets/late.txt", "later");

        registry.update("Assets/late.txt", CHANGED);

        test::eq(assets::try_get(registry, POEM)!!.text, "later");
    };
}

fn void a_folder_whose_name_starts_like_the_one_of_the_baked_files_is_not_baked() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        test::eq(registry.is_baked("Bakedness/a.poem"), false);
        test::eq(registry.is_baked("Baked/a.poem"), true);
    };
}

fn void a_source_has_the_id_of_the_asset() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.add_poem("b", 25, "two");
        registry.register_serializer(assets::serializer{Poem}({ "poem" }, &try_read_id, &unload_poem));

        test::eq(assets::try_load(registry, (assets::Handle{Poem}){ 25 })!!.text, "25");
    };
}

fn void each_baker_of_the_type_runs_in_the_order_of_the_registration() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_baker(assets::baker{Poem}(&try_add_x));
        registry.register_baker(assets::baker{Poem}(&try_add_y));
        registry.register_baker(assets::baker{Shelf}(fn(bake, shelf) => NOT_FOUND~));

        test::eq(assets::try_load(registry, POEM)!!.text, "ONExy");

        registry.unregister_baker(assets::baker{Poem}(&try_add_x));
        test::eq(assets::try_get(registry, POEM)!!.text, "ONEy"); // An asset in use bakes again.
    };
}

fn void a_baker_with_a_fault_bakes_no_asset() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_baker(assets::baker{Poem}(fn(bake, poem) => assets::BAD_MESH~));

        test::@error(assets::bake(registry, "Assets/a.poem"), assets::NOT_BAKED);
        test::@error(assets::try_load(registry, POEM), assets::NOT_LOADED);

        test::eq(disk.read("Baked/a.poem.poem"), "");
    };
}

fn void a_poem_cannot_need_itself_while_it_bakes() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_baker(assets::baker{Poem}(fn(bake, poem)
        {
            assets::try_load(bake.source.registry, POEM)!;
        }));

        test::@error(assets::bake(registry, "Assets/a.poem"), assets::NOT_BAKED);

        test::eq(disk.heard.count("it needs itself"), 1);
    };
}

fn void a_baker_cannot_register_a_serializer() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_baker(assets::baker{Poem}(fn(bake, poem)
        {
            if (bake.source.registry.register_serializer(poem_serializer())) return NOT_FOUND~;
        }));

        assets::bake(registry, "Assets/a.poem")!!;
    };
}

fn void a_file_that_did_not_change_does_not_bake_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");

        test::eq(assets::bake(registry, "Assets/a.poem")!!, "Baked/a.poem.poem");
        test::eq(assets::try_load(registry, POEM)!!.text, "ONE");

        test::eq(disk.bakes, 1);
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
            registry.bake_all("");
            disk.write(change.path, change.text);

            registry.bake_all("");

            test::eq(disk.bakes, 2);
        };
    }
}

fn void a_file_that_the_data_is_not_made_of_does_not_count() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");
        disk.write("Assets/other.txt", "two");

        registry.bake_all("");

        test::eq(disk.bakes, 1);
    };
}

fn void a_new_version_of_the_serializer_bakes_each_file_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");
        registry.serializers.items[^1].version = 1;

        registry.bake_all("");

        test::eq(disk.bakes, 2);
    };
}

fn void a_different_type_with_the_same_name_bakes_each_file_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");
        registry.serializers.items[^1].type = type_id(Shelf);
        registry.bakers.items[^1].type = type_id(Shelf);

        registry.bake_all("");

        test::eq(disk.bakes, 2);
    };
}

fn void a_baker_has_the_name_of_its_type() @test
{
    test::eq(assets::baker{SizeBox}(fn(bake, box) {}).name, "Box{Size}");
}

fn void a_change_of_the_steps_of_a_type_bakes_each_file_of_the_type_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");

        // Also for a baker with no version.
        registry.register_baker(assets::baker{Poem}(fn(bake, poem) {}));
        registry.bake_all("");
        test::eq(disk.bakes, 2);

        registry.bakers.items[^1].version = 1;
        registry.bake_all("");
        test::eq(disk.bakes, 3);
    };
}

fn void a_baker_of_a_different_type_bakes_no_file_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");
        registry.register_baker(assets::baker{Shelf}(fn(bake, shelf) {}, 7));

        registry.bake_all("");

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

        test::eq(registry.bake_all("Out"), false);

        test::eq(disk.read("Out/a.poem"), "use line.txt");
        test::eq(disk.read("Out/a.poem.poem"), "");
        test::eq(disk.heard.count("Assets/b.poem:1: It is bad."), 1);
        test::eq(disk.heard.count("Assets/deep/c.poem:1: It is bad."), 1);
        test::eq(disk.bakes, 3);
    };
}

fn void a_file_with_a_mistake_bakes_again_each_time() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.write("Assets/line.txt", "bad");
        test::eq(registry.bake_all(""), false);

        test::eq(registry.bake_all(""), false);

        test::eq(disk.heard.count("It is bad."), 2);
    };
}

fn void a_copy_that_does_not_take_the_data_fails() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.refused = "Out/a.poem.poem";

        test::eq(registry.bake_all("Out"), false);

        test::eq(disk.heard.count("Cannot write 'Out/a.poem.poem'."), 1);
    };
}

fn void a_baked_file_that_does_not_write_is_a_mistake() @test
{
    String[*] refused = { "Baked/a.poem.poem", "Baked/a.poem.poem.meta" };
    foreach (path : refused)
    {
        @with_disk(; Disk* disk, assets::Registry* registry)
        {
            disk.refused = path;

            test::@error(assets::bake(registry, "Assets/a.poem"), assets::NOT_BAKED);

            test::eq(disk.heard.count("Cannot write 'Baked/a.poem.poem'."), 1);
        };
    }
}

fn void a_record_that_did_not_write_bakes_the_file_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        disk.refused = RECORD;
        assets::bake(registry, "Assets/a.poem")!!;

        assets::bake(registry, "Assets/a.poem")!!;

        test::eq(disk.bakes, 2);
    };
}

fn void a_record_whose_write_stopped_part_way_does_not_count() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");
        String whole = disk.read(RECORD).tcopy();

        for (sz i = 0; i < whole.len; i++)
        {
            disk.write(RECORD, whole[:i]);
            assets::bake(registry, "Assets/a.poem")!!;
        }

        test::eq(disk.bakes, (int)whole.len + 1);
    };
}

fn void a_baked_file_that_is_gone_bakes_again() @test
{
    String[*] gone = { "Baked/a.poem.poem", "Baked/a.poem.poem.meta", "Baked/a.poem.2.poem" };
    foreach (path : gone)
    {
        @with_disk(; Disk* disk, assets::Registry* registry)
        {
            registry.register_baker(assets::baker{Poem}(&try_add_two));
            registry.bake_all("");
            disk.remove(path);

            registry.bake_all("");

            test::ne(disk.read(path), "");
            test::eq(disk.bakes, 2);
        };
    }
}

fn void a_change_of_an_included_file_loads_the_asset_again() @test
{
    bool[*] is_baked_cases = { false, true };
    foreach (is_baked : is_baked_cases)
    {
        @with_disk(; Disk* disk, assets::Registry* registry)
        {
            if (is_baked) registry.bake_all("");
            assets::try_load(registry, POEM)!!;
            disk.write("Assets/line.txt", "two");

            registry.update("Assets/line.txt", CHANGED);

            test::eq(assets::try_get(registry, POEM)!!.text, "TWO");
        };
    }
}

fn void a_change_of_an_included_file_loads_the_added_assets_in_use_again() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.register_trait(assets::trait_type{Parts}());
        registry.register_baker(assets::baker{Poem}(&try_add_two));
        assets::Handle{Poem} first = registry.try_get_trait(POEM, Parts)!!.first;
        assets::try_load(registry, first)!!; // The poem itself has no user.
        disk.write("Assets/line.txt", "two");

        registry.update("Assets/line.txt", CHANGED);

        test::eq(assets::try_get(registry, first)!!.text, "TWO 1");
    };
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

fn void a_save_during_a_bake_bakes_the_file_again() @test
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
        registry.bake_all("");
        assets::try_load(registry, POEM)!!;
        disk.write("Assets/a.poem", "alone");
        registry.update("Assets/a.poem", CHANGED);
        ulong before = assets::try_version(registry, POEM)!!;
        disk.write("Assets/line.txt", "two");

        registry.update("Assets/line.txt", CHANGED);

        test::eq(assets::try_version(registry, POEM)!!, before);
    };
}

fn void an_app_that_starts_with_baked_files_loads_an_asset_again_after_a_change_of_an_included_file() @test
{
    @with_disk(; Disk* disk, assets::Registry* registry)
    {
        registry.bake_all("");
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
        registry.register_baker(assets::baker{Poem}(&try_use_mood));
        assets::try_load(registry, POEM)!!;
        registry.try_get_trait(POEM, Mood)!!;
        assets::unload(registry, POEM);
        disk.write("Assets/a.poem.meta", `{ "id": 1, "Mood": { "word": "new" } }`);

        test::eq(assets::try_load(registry, POEM)!!.text, "new");

        registry.update("Assets/a.poem.meta", CHANGED);
        test::eq(assets::try_get(registry, POEM)!!.text, "new");
    };
}

// --- Private API ---

fn assets::Serializer poem_serializer()
{
    return assets::serializer{Poem}({ "poem" }, &try_read_poem, &unload_poem);
}

<*
 @param [&inout] registry
 @param [&inout] poem
*>
fn void unload_poem(assets::Registry* registry, Poem* poem) => poem.text.free(registry.allocator);

<* The baker that makes each poem of the tests bake. *>
fn assets::Baker upper_baker() => assets::baker{Poem}(&try_make_upper);

<*
 @param [&in] self
 @param [&inout] out
*>
fn void Poem.save(&self, DString* out) => out.append(self.text);

<*
 @param [&in] self
 @param [&inout] out
*>
fn void Shelf.save(&self, DString* out) => out.append("shelf");

<*
 Puts the text of the file that the poem names in the poem, in upper case.

 @param [&inout] bake
 @param [&inout] poem
*>
fn void? try_make_upper(assets::Bake* bake, Poem* poem) => @pool()
{
    assets::Registry* registry = bake.source.registry;
    Disk* disk = (Disk*)registry;
    String text = poem.text.trim();
    if (text.starts_with("use "))
    {
        text = registry.files.try_read_text(tmem, string::tformat("Assets/%s", text[4..].trim()))!;
    }
    disk.bakes++;
    if (disk.saved_in_bake.path) disk.write(disk.saved_in_bake.path, disk.saved_in_bake.text);
    if (text == "bad")
    {
        registry.log.error("%s:1: It is bad.", bake.source.path);
        return NOT_FOUND~;
    }
    set_text(bake, poem, text.to_upper_tcopy());
}

<*
 Adds two poems, or one for a poem with the text `SHORT`.

 @param [&inout] bake
 @param [&in] poem
*>
fn void? try_add_two(assets::Bake* bake, Poem* poem) => @pool()
{
    Parts* parts = bake.source.registry.add_trait(handle_of(bake), Parts);
    Parts made = { .first = bake.add(&&(Poem){ string::tformat("%s 1", poem.text) }) };
    if (poem.text != "SHORT") made.second = bake.add(&&(Poem){ string::tformat("%s 2", poem.text) });
    if (parts) *parts = made;
}

<*
 @param [&inout] bake
 @param [&inout] poem
*>
fn void? try_use_mood(assets::Bake* bake, Poem* poem)
{
    set_text(bake, poem, bake.source.registry.try_get_trait(handle_of(bake), Mood)!.word);
}

<*
 @param [&inout] bake
 @param [&in] poem
*>
fn void? try_change_mood(assets::Bake* bake, Poem* poem) => @pool()
{
    assets::Registry* registry = bake.source.registry;
    Mood* mood = registry.try_get_trait(handle_of(bake), Mood)!;
    String old = mood.word;
    mood.word = string::format(registry.allocator, "very %s", old);
    old.free(registry.allocator);
}

<*
 @param [&inout] bake
 @param [&inout] poem
*>
fn void? try_add_x(assets::Bake* bake, Poem* poem) => @pool()
{
    set_text(bake, poem, poem.text.tconcat("x"));
}

<*
 @param [&inout] bake
 @param [&inout] poem
*>
fn void? try_add_y(assets::Bake* bake, Poem* poem) => @pool()
{
    set_text(bake, poem, poem.text.tconcat("y"));
}

<*
 @param [&in] bake
 @param [&inout] poem
*>
fn void set_text(assets::Bake* bake, Poem* poem, String text)
{
    String old = poem.text;
    poem.text = text.copy(bake.source.registry.allocator);
    old.free(bake.source.registry.allocator);
}

<* @param [&in] bake *>
fn assets::Handle{Poem} handle_of(assets::Bake* bake) => { bake.source.id };

<* Runs the body with a poem that uses a file, and with a baker that bakes it. *>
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
    poem.text = ((String)source.data).copy(source.registry.allocator);
}

<*
 @param [&in] source
 @param [&inout] poem
*>
fn void? try_read_raw(assets::Source* source, Poem* poem)
{
    poem.text = string::format(source.registry.allocator, "raw %s", (String)source.data);
}

<*
 @param [&in] source
 @param [&inout] poem
*>
fn void? try_read_loud(assets::Source* source, Poem* poem)
{
    poem.text = string::format(source.registry.allocator, "%s!", (String)source.data);
}

<*
 @param [&in] source
 @param [&inout] poem
*>
fn void? try_read_id(assets::Source* source, Poem* poem)
{
    poem.text = string::format(source.registry.allocator, "%d", source.id);
}

<*
 Loads the poem 2 for the poem 1, and then reads a file.

 @param [&inout] bake
 @param [&inout] poem
*>
fn void? try_read_late(assets::Bake* bake, Poem* poem) => @pool()
{
    if (bake.source.id != POEM.id) return;
    assets::Registry* registry = bake.source.registry;
    assets::Handle{Poem} other = { 2 };
    assets::try_load(registry, other)!;
    assets::unload(registry, other);
    set_text(bake, poem, registry.files.try_read_text(tmem, "Assets/late.txt")!);
}

<* @param [&inout] self *>
fn void Disk.open(&self)
{
    self.assets.init(mem, &self.system, self.log, FOLDER);
    self.assets.register_serializer(poem_serializer());
    self.assets.register_baker(upper_baker());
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
