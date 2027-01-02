<* Tests of the file sink: its name has the date, and the app keeps only the newest files. *>
module magic::tests::debug;
import magic, magic::debug @public;

// --- Constants and faults ---

<* Eleven log files of "app", which is one more than the app keeps. The folder does not give them in order. *>
const FakeLibrary[] ELEVEN_LOGS = {
    { .file = "app_2024-02-29.log" },
    { .file = "app_2024-02-10.log" },
    { .file = "app_2023-12-31.log" },
    { .file = "app_2024-02-01.log" },
    { .file = "app_2024-02-02.log" },
    { .file = "app_2024-02-03.log" },
    { .file = "app_2024-02-04.log" },
    { .file = "app_2024-02-05.log" },
    { .file = "app_2024-02-06.log" },
    { .file = "app_2024-02-07.log" },
    { .file = "app_2024-02-08.log" },
};

// --- Public API ---

fn void a_line_goes_to_the_file_of_its_date() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.at(WARN, "a.c3", 7, "hi");

        String line = "write_file root/logs/app_2024-02-29.log [2024-02-29 13:14:15.016] [WARN] a.c3:7: hi\n";
        test::eq(machine.calls.count(line), 1);
    };
}

fn void a_line_of_the_next_day_goes_to_a_new_file() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.at(INFO, "a.c3", 7, "before");
        clock.api.datetime = fn(c) => { .year = 2024, .month = 3, .day = 1 };

        log.at(INFO, "a.c3", 7, "after");

        test::eq(machine.calls.count("write_file root/logs/app_2024-03-01.log"), 1);
    };
}

fn void the_app_deletes_only_the_oldest_log_over_the_limit() @test
{
    @with_log_file(ELEVEN_LOGS; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.at(INFO, "a.c3", 7, "hi");

        test::eq(machine.calls.count("delete_file"), 1);
        test::eq(machine.calls.count("delete_file root/logs/app_2023-12-31.log"), 1);
    };
}

fn void the_app_looks_for_old_logs_one_time_each_day() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.at(INFO, "a.c3", 7, "one");
        log.at(INFO, "a.c3", 7, "two");

        test::eq(machine.calls.count("read_dir"), 1);
    };
}

fn void a_file_that_is_not_a_log_of_the_app_does_not_count() @test
{
    FakeLibrary[11] held = ELEVEN_LOGS[:11];
    held[0].file = "app_notes.log";
    held[1].file = "app_2_2024-02-10.log";
    held[2].file = "my_app_2023-12-31.log";
    @with_log_file(&held; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.at(INFO, "a.c3", 7, "hi");

        test::eq(machine.calls.count("delete_file"), 0);
    };
}

fn void a_file_that_refuses_a_line_gets_no_more_lines() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        machine.refuses = true;

        log.at(INFO, "a.c3", 7, "one");
        log.at(INFO, "a.c3", 7, "two");

        test::eq(machine.calls.count("write_file"), 1);
    };
}

fn void the_other_sinks_get_one_warning_when_the_file_refuses_a_line() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.register_sink(&machine.heard);
        machine.refuses = true;

        log.at(INFO, "a.c3", 7, "one");
        log.at(INFO, "a.c3", 7, "two");

        test::eq(machine.heard.count("Writing in 'root/logs' failed"), 1);
        test::eq(machine.heard.count("two"), 1);
    };
}

fn void the_file_name_has_no_character_that_a_file_name_cannot_have() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        debug::FileSink sink;
        sink.init(mem, log, &files, clock, "root", "a/b: c");
        defer sink.free();
        log.register_sink(&sink);

        log.at(INFO, "a.c3", 7, "hi");

        test::eq(machine.calls.count("write_file root/logs/a_b_ c_2024-02-29.log"), 1);
    };
}

fn void the_app_makes_the_folder_one_time_each_day() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.at(INFO, "a.c3", 7, "one");
        test::eq(machine.calls.count("create_dir root/logs"), 1);

        log.at(INFO, "a.c3", 7, "two");

        test::eq(machine.calls.count("create_dir root/logs"), 1);
    };
}

fn void a_name_that_is_almost_a_log_name_does_not_count() @test
{
    const String[*] NAMES = {
        "xyz_2023-12-31.log",
        "app_2023x12-31.log",
        "app_2023-1a-31.log",
        "app_2023-12-31.log.txt",
    };
    foreach (name : NAMES)
    {
        FakeLibrary[11] held = ELEVEN_LOGS[:11];
        held[2].file = name;
        @with_log_file(&held; debug::Log* log, platform::Clock* clock, Machine* machine)
        {
            log.at(INFO, "a.c3", 7, "hi");

            test::eq(machine.calls.count("delete_file"), 0);
        };
    }
}

fn void a_file_name_has_no_character_that_an_os_refuses() @test
{
    String name = debug::to_file_name(mem, "a/b\\c: \"d\"?\t");
    defer name.free(mem);

    test::eq(name, "a_b_c_ _d___");
}

fn void a_text_that_is_a_file_name_stays_the_same() @test
{
    String name = debug::to_file_name(mem, "My Game 2.0");
    defer name.free(mem);

    test::eq(name, "My Game 2.0");
}

// --- Private API ---

<* Run the body with a log that has a file of "app", on a machine that holds `held`. Its date is 2024-02-29. *>
macro @with_log_file(FakeLibrary[] held = {}; @body(debug::Log* log, platform::Clock* clock, Machine* machine))
{
    support::@with_machine(held; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        platform::Clock clock = { .api = support::CLOCK, .backend = machine };
        debug::Log log;
        log.is_open = true; // Not `init`, so that the test does not write to the console.
        defer log.free();
        debug::FileSink sink;
        sink.init(mem, &log, &files, &clock, "root", "app");
        defer sink.free();
        log.register_sink(&sink);
        @body(&log, &clock, machine);
    };
}
