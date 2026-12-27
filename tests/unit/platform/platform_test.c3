<* Tests of the platform: each method calls its `Api` entry, and `read_dir` filters the names. *>
module magic::tests::platform;
import std::io, magic;

const FakeLibrary[] THREE_FILES = { { .file = "a.txt" }, { .file = "b.dat" }, { .file = "c.txt" } };

const FakeLibrary[] ONE_LIBRARY = { { .file = "one.so", .code = &in_the_library } };

<* Run the body with a platform on a machine holding `files`. *>
macro @with_platform(FakeLibrary[] files = {}; @body(Platform* platform, Machine* machine))
{
    support::@with_machine(files; Machine* machine)
    {
        Platform platform = { .api = support::PLATFORM, .backend = machine };
        @body(&platform, machine);
    };
}

fn void setup_asks_the_table() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.setup();

        test::eq(machine.calls.at(0), "setup");
    };
}

fn void setup_answers_what_the_table_answers() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        machine.refuses = true;

        bool up = platform.setup();

        test::eq(up, false);
    };
}

fn void cleanup_asks_the_table() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.cleanup();

        test::eq(machine.calls.at(0), "cleanup");
    };
}

fn void set_window_asks_the_table() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.set_window();

        test::eq(machine.calls.at(0), "set_window");
    };
}

fn void pump_answers_whether_the_window_is_still_there() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        machine.running = true;

        bool running = platform.pump();

        test::eq(running, true);
    };
}

fn void poll_event_hands_out_the_platforms_event() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        machine.pending_events = 1;
        Event evt;

        platform.poll_event(&evt);

        test::eq(evt.code, events::Code.WINDOW_OPENED);
    };
}

fn void poll_event_answers_false_once_there_are_no_more() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        Event evt;

        bool more = platform.poll_event(&evt);

        test::eq(more, false);
    };
}

fn void sleep_hands_on_how_long() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.sleep(5);

        test::eq(machine.calls.at(0), "sleep 5.000000");
    };
}

fn void timestamp_is_the_tables_clock() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        machine.now = 125;

        Millis now = platform.timestamp();

        test::eq(now, 125.0);
    };
}

fn void datetime_is_the_tables_calendar() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        DateTime now = platform.datetime();

        test::eq(now.year, 2024);
    };
}

fn void copy_file_hands_on_both_paths_in_order() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.copy_file("from", "to");

        test::eq(machine.calls.at(0), "copy_file from to");
    };
}

fn void move_file_hands_on_both_paths_in_order() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.move_file("from", "to");

        test::eq(machine.calls.at(0), "move_file from to");
    };
}

fn void delete_file_hands_on_the_path() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.delete_file("gone");

        test::eq(machine.calls.at(0), "delete_file gone");
    };
}

fn void has_file_hands_on_the_path() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.has_file("there");

        test::eq(machine.calls.at(0), "has_file there");
    };
}

fn void has_dir_hands_on_the_path() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.has_dir("folder");

        test::eq(machine.calls.at(0), "has_dir folder");
    };
}

fn void create_dir_hands_on_the_path() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.create_dir("folder");

        test::eq(machine.calls.at(0), "create_dir folder");
    };
}

fn void delete_dir_hands_on_the_path() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.delete_dir("folder");

        test::eq(machine.calls.at(0), "delete_dir folder");
    };
}

fn void a_file_operation_answers_what_the_table_answers() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        machine.refuses = true;

        bool copied = platform.copy_file("from", "to");

        test::eq(copied, false);
    };
}

fn void modified_time_is_the_files_stamp() @test
{
    @with_platform(THREE_FILES; Platform* platform, Machine* machine)
    {
        machine.library("b.dat").stamp = 77;

        long stamp = platform.modified_time("Gems/b.dat");

        test::eq(stamp, 77L);
    };
}

fn void write_file_hands_on_the_path_and_the_data() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        platform.write_file("notes.txt", "a line");

        test::eq(machine.calls.at(0), "write_file notes.txt a line");
    };
}

fn void write_file_says_when_the_file_did_not_take_the_data() @test
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        machine.refuses = true;

        bool written = platform.write_file("notes.txt", "a line");

        test::@check(!written);
    };
}

fn void read_text_is_the_files_contents() @test => @pool()
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        String? text = platform.read_text(tmem, "notes.txt");

        test::eq(text ?? "", "the text of notes.txt");
    };
}

fn void read_text_of_a_file_that_does_not_read_fails() @test => @pool()
{
    @with_platform(; Platform* platform, Machine* machine)
    {
        machine.refuses = true;

        String? text = platform.read_text(tmem, "notes.txt");

        test::@error(text, io::FILE_NOT_FOUND);
    };
}

fn void read_dir_keeps_only_names_containing_the_filter() @test => @pool()
{
    @with_platform(THREE_FILES; Platform* platform, Machine* machine)
    {
        String[] names = platform.read_dir(tmem, "folder", ".txt");

        test::eq(names.len, 2);
    };
}

fn void read_dir_keeps_the_filtered_names_in_order() @test => @pool()
{
    @with_platform(THREE_FILES; Platform* platform, Machine* machine)
    {
        String[] names = platform.read_dir(tmem, "folder", ".txt");

        test::eq(names[1], "c.txt");
    };
}

fn void read_dir_with_no_filter_lists_every_entry() @test => @pool()
{
    @with_platform(THREE_FILES; Platform* platform, Machine* machine)
    {
        String[] names = platform.read_dir(tmem, "folder");

        test::eq(names.len, 3);
    };
}

fn void read_dir_with_a_filter_nothing_matches_lists_nothing() @test => @pool()
{
    @with_platform(THREE_FILES; Platform* platform, Machine* machine)
    {
        String[] names = platform.read_dir(tmem, "folder", ".png");

        test::eq(names.len, 0);
    };
}

fn void read_dir_stays_out_of_subfolders_unless_asked() @test => @pool()
{
    @with_platform(THREE_FILES; Platform* platform, Machine* machine)
    {
        platform.read_dir(tmem, "folder");

        test::eq(machine.calls.at(0), "read_dir folder");
    };
}

fn void read_dir_passes_on_a_request_for_subfolders() @test => @pool()
{
    @with_platform(THREE_FILES; Platform* platform, Machine* machine)
    {
        platform.read_dir(tmem, "folder", recursive: true);

        test::eq(machine.calls.at(0), "read_dir folder and below");
    };
}

fn int in_the_library() => 1;

fn int outside_the_library() => 2;

fn void open_library_opens_the_file_named() @test
{
    @with_platform(ONE_LIBRARY; Platform* platform, Machine* machine)
    {
        void* library = platform.open_library("Gems/one.so");

        test::eq(library, (void*)machine.library("one.so"));
    };
}

fn void a_library_that_is_not_there_does_not_open() @test
{
    @with_platform(ONE_LIBRARY; Platform* platform, Machine* machine)
    {
        void* library = platform.open_library("Gems/other.so");

        test::eq(library, null);
    };
}

fn void close_library_closes_the_library_handed_in() @test
{
    @with_platform(ONE_LIBRARY; Platform* platform, Machine* machine)
    {
        platform.close_library(machine.library("one.so"));

        test::eq(machine.calls.at(0), "close_library one.so");
    };
}

fn void find_symbol_looks_in_the_library_handed_in() @test
{
    FakeLibrary[] libraries = { { .file = "one.so" }, { .file = "gem.so", .describe = &describes_nothing } };
    @with_platform(libraries; Platform* platform, Machine* machine)
    {
        void* found = platform.find_symbol(machine.library("gem.so"), "mg_gem_describe");

        test::eq(found, (void*)&describes_nothing);
    };
}

<* @param [&out] desc *>
fn uint describes_nothing(void* desc, uint abi) => 0;

fn void a_library_has_the_address_of_its_own_code() @test
{
    @with_platform(ONE_LIBRARY; Platform* platform, Machine* machine)
    {
        void* library = platform.library_of(&in_the_library);

        bool holds = platform.has_address(library, &in_the_library);

        test::eq(holds, true);
    };
}

fn void a_library_does_not_hold_code_from_outside_it() @test
{
    @with_platform(ONE_LIBRARY; Platform* platform, Machine* machine)
    {
        void* library = platform.library_of(&in_the_library);

        bool holds = platform.has_address(library, &outside_the_library);

        test::eq(holds, false);
    };
}

fn void no_library_has_an_address_that_is_in_none() @test
{
    @with_platform(ONE_LIBRARY; Platform* platform, Machine* machine)
    {
        void* library = platform.library_of(&outside_the_library);

        bool holds = platform.has_address(library, &outside_the_library);

        test::eq(holds, false);
    };
}
