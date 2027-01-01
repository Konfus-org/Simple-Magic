<* Tests of the files: each method calls its entry of the `FileSystemApi`, and `read_dir` filters the names. *>
module magic::tests::platform;
import std::collections::list, magic;

// --- Constants and faults ---

const FakeLibrary[] THREE_FILES = { { .file = "a.txt" }, { .file = "b.dat" }, { .file = "c.txt" } };

// --- Public API ---

fn void copy_file_hands_on_both_paths_in_order() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.copy_file("from", "to");

        test::eq(machine.calls.at(0), "copy_file from to");
    };
}

fn void move_file_hands_on_both_paths_in_order() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.move_file("from", "to");

        test::eq(machine.calls.at(0), "move_file from to");
    };
}

fn void delete_file_hands_on_the_path() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.delete_file("gone");

        test::eq(machine.calls.at(0), "delete_file gone");
    };
}

fn void has_file_hands_on_the_path() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.has_file("there");

        test::eq(machine.calls.at(0), "has_file there");
    };
}

fn void has_dir_hands_on_the_path() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.has_dir("folder");

        test::eq(machine.calls.at(0), "has_dir folder");
    };
}

fn void create_dir_hands_on_the_path() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.create_dir("folder");

        test::eq(machine.calls.at(0), "create_dir folder");
    };
}

fn void delete_dir_hands_on_the_path() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.delete_dir("folder");

        test::eq(machine.calls.at(0), "delete_dir folder");
    };
}

fn void each_file_operation_answers_what_the_table_answers() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        foreach (answer : (bool[2]){ true, false })
        {
            machine.refuses = !answer;
            test::eq(files.copy_file("from", "to"), answer);
            test::eq(files.move_file("from", "to"), answer);
            test::eq(files.delete_file("a"), answer);
            test::eq(files.has_file("a"), answer);
            test::eq(files.has_dir("a"), answer);
            test::eq(files.create_dir("a"), answer);
            test::eq(files.delete_dir("a"), answer);
            test::eq(files.write_file("a", "b"), answer);
        }
    };
}

fn void modified_time_is_the_files_stamp() @test
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        machine.library("b.dat").stamp = 77;

        long stamp = files.modified_time("Gems/b.dat");

        test::eq(stamp, 77L);
    };
}

fn void write_file_hands_on_the_path_and_the_data() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        files.write_file("notes.txt", "a line");

        test::eq(machine.calls.at(0), "write_file notes.txt a line");
    };
}

fn void write_file_says_when_the_file_did_not_take_the_data() @test
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        machine.refuses = true;

        bool written = files.write_file("notes.txt", "a line");

        test::@check(!written);
    };
}

fn void read_text_is_the_files_contents() @test => @pool()
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        String? text = files.try_read_text(tmem, "notes.txt");

        test::eq(text ?? "", "the text of notes.txt");
    };
}

fn void read_text_of_a_file_that_does_not_read_fails() @test => @pool()
{
    @with_files(; platform::FileSystem* files, Machine* machine)
    {
        machine.refuses = true;

        String? text = files.try_read_text(tmem, "notes.txt");

        test::@error(text, platform::FILE_NOT_FOUND);
    };
}

fn void read_dir_keeps_only_names_containing_the_filter() @test => @pool()
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        String[] names = files.read_dir(tmem, "folder", ".txt");

        test::eq(names.len, 2);
    };
}

fn void read_dir_keeps_the_filtered_names_in_order() @test => @pool()
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        String[] names = files.read_dir(tmem, "folder", ".txt");

        test::eq(names[1], "c.txt");
    };
}

fn void read_dir_with_no_filter_lists_every_entry() @test => @pool()
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        String[] names = files.read_dir(tmem, "folder");

        test::eq(names.len, 3);
    };
}

fn void read_dir_with_a_filter_nothing_matches_lists_nothing() @test => @pool()
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        String[] names = files.read_dir(tmem, "folder", ".png");

        test::eq(names.len, 0);
    };
}

fn void read_dir_stays_out_of_subfolders_unless_asked() @test => @pool()
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        files.read_dir(tmem, "folder");

        test::eq(machine.calls.at(0), "read_dir folder");
    };
}

fn void read_dir_passes_on_a_request_for_subfolders() @test => @pool()
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        files.read_dir(tmem, "folder", recursive: true);

        test::eq(machine.calls.at(0), "read_dir folder and below");
    };
}

fn void read_dir_with_a_filter_gives_the_names_that_have_it_and_frees_the_others() @test
{
    @with_files(THREE_FILES; platform::FileSystem* files, Machine* machine)
    {
        files.api.read_dir = fn(f, allocator, path, recursive)
        {
            String[] names = alloc::new_array(allocator, String, 3);
            names[0] = "a.txt".copy(allocator);
            names[1] = (env::WIN32 ? "deep\\a.meta" : "deep/a.meta").copy(allocator);
            names[2] = "b.txt".copy(allocator);
            return names;
        };
        memory::Ledger ledger;
        Allocator allocator = ledger.allocator(STRING);

        String[] names = files.read_dir(allocator, "folder", ".meta");

        test::eq(names.len, 1);
        test::eq(names[0], "deep/a.meta");
        names[0].free(allocator);
        alloc::free(allocator, names.ptr);
        test::eq(ledger.usage_for(STRING).live(), 0);
    };
}

fn void try_read_text_keeps_each_file_one_time_for_who_asks() @test => @pool()
{
    String text = "one";
    platform::FileSystem files = {
        .api.try_read_file = fn(f, allocator, path)
        {
            if (path == "gone") return platform::FILE_NOT_FOUND~;
            return (char[])(*(String*)f.backend).copy(allocator);
        },
        .backend = &text,
    };
    List{platform::FileRead} reads;
    reads.tinit();
    (void)files.try_read_text(tmem, "before");
    files.reads = &reads;

    (void)files.try_read_text(tmem, "a");
    (void)files.try_read_text(tmem, "gone");
    (void)files.try_read_text(tmem, "a");

    test::eq(reads.len(), 2);
    test::eq(reads[0].path, "a");
    test::eq(reads[0].hash, platform::hash_of("one"));
    test::eq(reads[1].path, "gone");
    test::eq(reads[1].hash, 0ul);

    text = "two";
    (void)files.try_read_text(tmem, "a");

    test::eq(reads[0].hash, platform::HASH_OF_TWO);
}

// --- Private API ---

<* Run the body with the files on a machine that holds `held`. *>
macro @with_files(FakeLibrary[] held = {}; @body(platform::FileSystem* files, Machine* machine))
{
    support::@with_machine(held; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        @body(&files, machine);
    };
}
