<* Tests of the program that prepares the assets in the build: what it writes, and when the cache counts. *>
module magic::tests::magic_build;
import std::collections::list, magic, magic_build, magic::tests::support;

// --- Constants and faults ---

const String FOLDER = "Assets";

const String LIST = "list";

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
    int prepares; // How many times the loader prepared a file.
}

// --- Public API ---

fn void prepare_all_puts_the_data_in_the_place_of_the_file() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        test::eq(preparer.prepare_all(), true);

        test::eq(disk.read("Assets/a.poem"), "\0magic prepared\nONE");
        test::eq(disk.read("Assets/a.poem.meta"), `{ "id": 1 }`);
        test::eq(disk.read("Assets/line.txt"), "one");
    };
}

fn void a_file_that_did_not_change_comes_from_the_cache() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();
        disk.write("Assets/a.poem", "use line.txt");

        test::eq(preparer.prepare_all(), true);

        test::eq(disk.prepares, 1);
        test::eq(disk.read("Assets/a.poem"), "\0magic prepared\nONE");
    };
}

fn void each_thing_that_the_data_is_made_of_prepares_the_file_again() @test
{
    DiskFile[*] changes = {
        { "Assets/a.poem", "use  line.txt" },
        { "Assets/a.poem.meta", `{ "id": 2 }` },
        { "Assets/line.txt", "two" },
    };
    foreach (change : changes)
    {
        @with_disk(; Disk* disk, magic_build::Preparer* preparer)
        {
            preparer.prepare_all();
            disk.write("Assets/a.poem", "use line.txt");
            disk.write(change.path, change.text);

            preparer.prepare_all();

            test::eq(disk.prepares, 2);
        };
    }
}

fn void a_file_that_the_data_is_not_made_of_does_not_count() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();
        disk.write("Assets/a.poem", "use line.txt");
        disk.write("Assets/other.txt", "two");

        preparer.prepare_all();

        test::eq(disk.prepares, 1);
    };
}

fn void a_new_version_of_the_gems_prepares_each_file_again() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();
        disk.write("Assets/a.poem", "use line.txt");
        preparer.version = "2";

        preparer.prepare_all();

        test::eq(disk.prepares, 2);
    };
}

fn void a_mistake_in_one_file_changes_no_file_and_each_mistake_is_in_the_log() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        disk.add_poem("b", 2, "bad");
        disk.add_poem("deep/c", 3, "bad");

        test::eq(preparer.prepare_all(), false);

        test::eq(disk.read("Assets/a.poem"), "use line.txt");
        test::eq(disk.heard.count("Assets/b.poem:1: It is bad."), 1);
        test::eq(disk.heard.count("Assets/deep/c.poem:1: It is bad."), 1);
        test::eq(disk.prepares, 3);
    };
}

fn void a_file_with_a_mistake_is_prepared_again_in_the_next_build() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        disk.write("Assets/line.txt", "bad");
        test::eq(preparer.prepare_all(), false);

        test::eq(preparer.prepare_all(), false);

        test::eq(disk.heard.count("It is bad."), 2);
    };
}

fn void a_file_that_the_cache_does_not_take_fails_the_build() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        disk.refused = "Assets/a.poem";

        test::eq(preparer.prepare_all(), false);

        test::eq(disk.heard.count("Cannot write 'Assets/a.poem'."), 1);
    };
}

fn void an_entry_whose_write_stopped_part_way_does_not_count() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();
        disk.write("Assets/a.poem", "use line.txt");
        foreach (&file : disk.files)
        {
            if (!file.path.ends_with(".needs")) continue;
            String part = file.text[:file.text.len - 20].copy(mem);
            file.text.free(mem);
            file.text = part;
        }

        preparer.prepare_all();

        test::eq(disk.prepares, 2);
    };
}

fn void an_entry_that_stopped_after_a_full_line_does_not_count() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();
        disk.write("Assets/a.poem", "use line.txt");
        disk.write("Assets/line.txt", "two");
        foreach (&file : disk.files)
        {
            if (!file.path.ends_with(".needs")) continue;
            // The hash of the last file has 16 signs, and the line before it is whole.
            String part = file.text[:(file.text.index_of(" line.txt") ?? 0) - 16].copy(mem);
            file.text.free(mem);
            file.text = part;
        }

        preparer.prepare_all();

        test::eq(disk.read("Assets/a.poem"), "\0magic prepared\nTWO");
    };
}

fn void a_folder_that_is_prepared_stays_as_it_is() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();

        test::eq(preparer.prepare_all(), true);

        test::eq(disk.prepares, 1);
        test::eq(disk.read("Assets/a.poem"), "\0magic prepared\nONE");
    };
}

fn void a_file_can_need_one_that_is_prepared_too() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        disk.add_poem("b", 2, "use a.poem");

        test::eq(preparer.prepare_all(), true);

        test::eq(disk.read("Assets/b.poem"), "\0magic prepared\nUSE LINE.TXT");
    };
}

fn void a_file_outside_the_folder_is_a_mistake() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        disk.write("Assets/a.poem", "from far.txt");
        disk.write("far.txt", "one");

        test::eq(preparer.prepare_all(), false);

        test::eq(disk.heard.count("'a.poem' needs 'far.txt', which is not in the folder of the assets."), 1);
    };
}

fn void list_changed_leaves_a_new_file_for_the_app() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        test::eq(preparer.list_changed(LIST), true);

        test::eq(disk.prepares, 0);
        test::eq(disk.read("Assets/a.poem"), "use line.txt");
        test::eq(disk.read(LIST).ends_with(" a.poem\n"), true);
    };
}

fn void list_changed_takes_what_the_cache_has() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();
        disk.write("Assets/a.poem", "use line.txt");
        disk.add_poem("b", 2, "use a.poem");

        test::eq(preparer.list_changed(LIST), true);

        test::eq(disk.read("Assets/a.poem"), "\0magic prepared\nONE");
        test::eq(disk.read(LIST).contains("a.poem"), false);
        test::eq(disk.read(LIST).ends_with(" b.poem\n"), true);
    };
}

fn void list_changed_says_if_a_file_does_not_take_its_data() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        preparer.prepare_all();
        disk.write("Assets/a.poem", "use line.txt");
        disk.refused = "Assets/a.poem";
        test::eq(preparer.list_changed(LIST), false);

        disk.write("Assets/a.poem", "use line.txt");
        disk.refused = LIST;

        test::eq(preparer.list_changed(LIST), false);
    };
}

fn void the_stamp_in_the_list_is_new_after_a_change_that_the_file_can_include() @test
{
    DiskFile[*] changes = {
        { "Assets/a.poem", "use  line.txt" },
        { "Assets/a.poem.meta", `{ "id": 2 }` },
        { "Assets/line.txt", "two" },
        { "Assets/b.poem", "three" },
    };
    foreach (change : changes)
    {
        @with_disk(; Disk* disk, magic_build::Preparer* preparer)
        {
            preparer.list_changed(LIST);
            String before = disk.read(LIST).tcopy();
            preparer.list_changed(LIST);
            test::eq(disk.read(LIST), before);
            disk.write(change.path, change.text);

            preparer.list_changed(LIST);

            test::ne(disk.read(LIST), before);
        };
    }
}

fn void the_stamp_does_not_change_with_an_asset_of_a_different_kind() @test
{
    @with_disk(; Disk* disk, magic_build::Preparer* preparer)
    {
        disk.write("Assets/b.other", "one");
        disk.write("Assets/b.other.meta", "{}");
        preparer.list_changed(LIST);
        String before = disk.read(LIST).tcopy();
        disk.write("Assets/b.other", "two");

        preparer.list_changed(LIST);

        test::eq(disk.read(LIST), before);
    };
}

// --- Private API ---

<* Runs the body with a poem that uses a file, and with a loader that prepares it. *>
macro @with_disk(; @body(Disk* disk, magic_build::Preparer* preparer))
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
        disk.assets.init(mem, &disk.system, log, FOLDER);
        disk.assets.register_loader(assets::loader{Poem}({ "poem" }, &try_load_poem, null, &try_prepare_poem));
        defer disk.free();
        magic_build::Preparer preparer = {
            .assets = &disk.assets, .folder = FOLDER, .cache = "Cache", .version = "1"
        };
        @body(&disk, &preparer);
    };
}

<*
 @param [&in] source
 @param [&inout] poem
*>
fn void? try_load_poem(assets::Source* source, Poem* poem) => NOT_FOUND~; // Only an app loads one.

<*
 Gives the text of the file that the poem names, in upper case.

 @param [&in] source
*>
fn char[]? try_prepare_poem(assets::Source* source, Allocator allocator)
{
    platform::FileSystem* files = source.registry.files;
    String text = ((String)source.data).trim();
    if (text.starts_with("use ")) text = files.try_read_text(tmem, string::tformat("Assets/%s", text[4..].trim()))!;
    if (text.starts_with("from ")) text = files.try_read_text(tmem, text[5..])!;
    disk_of(source).prepares++;
    if (text == "bad")
    {
        source.registry.log.error("%s:1: It is bad.", source.path);
        return NOT_FOUND~;
    }
    return (char[])text.to_upper_copy(allocator);
}

<* @param [&in] source *>
fn Disk* disk_of(assets::Source* source) => (Disk*)source.registry;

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
