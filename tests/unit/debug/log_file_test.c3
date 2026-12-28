<* Tests of the log file: its name has the date, and the app keeps only the newest files. *>
module magic::tests::debug;
import magic;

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

fn void a_closed_file_gets_no_more_lines() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.close_file();

        log.at(INFO, "a.c3", 7, "hi");

        test::eq(machine.calls.count("write_file"), 0);
    };
}

fn void a_file_that_opens_replaces_the_file_that_was_open() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        log.open_file(&files, clock, "root", "second");

        log.at(INFO, "a.c3", 7, "hi");

        test::eq(machine.calls.count("write_file"), 1);
        test::eq(machine.calls.count("write_file root/logs/second_2024-02-29.log"), 1);
    };
}

fn void a_logger_hears_each_line_that_goes_to_the_file() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        log.register(&support::hear, &machine.heard);

        log.at(INFO, "a.c3", 7, "hi");

        test::eq(machine.heard.at(0), "hi");
    };
}

fn void the_file_name_has_no_character_that_a_file_name_cannot_have() @test
{
    @with_log_file(; debug::Log* log, platform::Clock* clock, Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        log.open_file(&files, clock, "root", "a/b: c");

        log.at(INFO, "a.c3", 7, "hi");

        test::eq(machine.calls.count("write_file root/logs/a_b_ c_2024-02-29.log"), 1);
    };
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
        log.init(mem);
        defer log.free();
        log.open_file(&files, &clock, "root", "app");
        @body(&log, &clock, machine);
    };
}
