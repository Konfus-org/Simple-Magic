<* The log: where its level macros send their lines. *>
module magic::tests::debug;
import magic;

// --- Types ---

<* A sink that puts its name before each line. *>
struct Named (debug::LogSink)
{
    String name;
    Heard* heard; // Not owned.
}

<* A sink that keeps where each line comes from. *>
struct CallSites (debug::LogSink)
{
    Heard* heard; // Not owned.
}

<* A sink whose first field is a sink, so the two have one address. *>
struct Outer (debug::LogSink)
{
    CallSites inner;
    usz lines;
}

// --- Public API ---

fn void a_sink_gets_the_level_and_message() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        log.register_sink(&first);

        log.error("value %d", 42);

        test::eq(heard.at(0), "first ERROR:value 42");
    };
}

fn void each_level_macro_logs_at_its_level() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        log.register_sink(&first);

        log.info("i");
        log.warn("w");
        log.fatal("f");

        test::eq(heard.at(0), "first INFO:i");
        test::eq(heard.at(1), "first WARN:w");
        test::eq(heard.at(2), "first FATAL:f");
    };
}

fn void levels_a_build_leaves_out_log_nothing() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        log.register_sink(&first);

        log.trace("t");
        log.verbose("v");
        log.debug("d");

        test::eq(
            heard.len(),
            (sz)debug::TRACE_ENABLED + (sz)debug::VERBOSE_ENABLED + (sz)debug::DEBUG_ENABLED
        );
    };
}

fn void sinks_get_a_line_in_the_order_of_their_registration() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        Named second = { "second", heard };
        log.register_sink(&first);
        log.register_sink(&second);

        log.error("x");

        test::eq(heard.at(0), "first ERROR:x");
        test::eq(heard.at(1), "second ERROR:x");
    };
}

fn void a_removed_sink_gets_no_more_lines() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        log.register_sink(&first);

        log.unregister_sink(&first);
        log.error("x");

        test::eq(heard.len(), 0);
    };
}

fn void removing_a_sink_that_the_log_does_not_have_keeps_the_others() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        Named second = { "second", heard };
        log.register_sink(&first);

        log.unregister_sink(&second);
        log.error("x");

        test::eq(heard.len(), 1);
    };
}

fn void removing_a_sink_keeps_the_others_in_order() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        Named second = { "second", heard };
        Named third = { "third", heard };
        log.register_sink(&first);
        log.register_sink(&second);
        log.register_sink(&third);

        log.unregister_sink(&first);
        log.error("x");

        test::eq(heard.at(0), "second ERROR:x");
        test::eq(heard.at(1), "third ERROR:x");
    };
}

fn void removing_a_sink_keeps_the_one_that_it_is_a_part_of() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Outer outer = { .inner = { heard } };
        log.register_sink(&outer);
        log.register_sink(&outer.inner);

        log.unregister_sink(&outer.inner);
        log.error("x");

        test::eq(outer.lines, (usz)1);
        test::eq(heard.len(), 0);
    };
}

fn void the_level_macros_report_their_call_site() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        CallSites sites = { heard };
        log.register_sink(&sites);

        int line = $$LINE + 1;
        log.error("here");

        test::eq(heard.at(0), string::tformat("log_test.c3:%d", line));
    };
}

fn void at_reports_the_call_site_it_is_given() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        CallSites sites = { heard };
        log.register_sink(&sites);

        log.at(WARN, "elsewhere.c", 7, "relayed");

        test::eq(heard.at(0), "elsewhere.c:7");
    };
}

fn void at_logs_at_the_level_it_is_given() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        Named first = { "first", heard };
        log.register_sink(&first);

        log.at(WARN, "elsewhere.c", 7, "[%s] %s", "SDL", "hi");

        test::eq(heard.at(0), "first WARN:[SDL] hi");
    };
}

<* The test runner finds the memory that `free` leaves. *>
fn void a_log_starts_with_the_console_and_the_file() @test
{
    support::@with_machine(; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        platform::Clock clock = { .api = support::CLOCK, .backend = machine };
        debug::Log log;
        log.init(&files, &clock, "root", "app");
        defer log.free();

        log.info("hi");

        test::eq(log.sinks.len(), 2);
        test::@check(log.sinks[0].ptr == &log.console, "the first sink is not the console");
        test::eq(machine.calls.count("write_file root/logs/app_"), 1);
    };
}

fn void init_gives_the_lines_from_before_it_to_each_sink() @test
{
    support::@with_machine(; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        platform::Clock clock = { .api = support::CLOCK, .backend = machine };
        Named first = { "first", &machine.heard };
        debug::Log log;
        defer log.free();
        log.register_sink(&first);
        log.warn("one");
        log.info("two %d", 2);
        test::eq(machine.heard.len(), 0);

        log.init(&files, &clock, "root", "app");
        log.info("three");

        test::eq(machine.heard.len(), 3);
        test::eq(machine.heard.at(0), "first WARN:one");
        test::eq(machine.heard.at(1), "first INFO:two 2");
        test::eq(machine.heard.at(2), "first INFO:three");
        test::eq(machine.calls.count("write_file root/logs/app_"), 3);
    };
}

fn void a_line_that_waits_keeps_its_call_site() @test
{
    support::@with_machine(; Machine* machine)
    {
        platform::FileSystem files = { .api = support::FILES, .backend = machine };
        platform::Clock clock = { .api = support::CLOCK, .backend = machine };
        CallSites sites = { &machine.heard };
        debug::Log log;
        defer log.free();
        log.register_sink(&sites);
        char[*] file = "elsewhere.c";
        log.at(WARN, (String)file[..], 7, "relayed");
        file[0] = 'X';

        log.init(&files, &clock, "root", "app");

        test::eq(machine.heard.at(0), "elsewhere.c:7");
    };
}

fn void the_waiting_text_has_each_line_that_waits() @test => @pool()
{
    debug::Log log;
    defer log.free();
    log.at(ERROR, "app.c3", 7, "one");
    log.at(WARN, "app.c3", 9, "two %d", 2);

    String text = log.waiting_text(tmem);

    test::eq(text, "[ERROR] app.c3:7: one\n[WARN] app.c3:9: two 2\n");
}

<* The test runner finds the memory that `free` leaves. *>
fn void a_log_with_no_init_frees_the_lines_that_wait() @test
{
    debug::Log log;
    log.warn("lost");

    log.free();

    test::eq(log.queue.len(), 0);
}

// --- Private API ---

<*
 @param [&in] self
 @param [&in] line
*>
fn void Named.write(&self, debug::Line* line) @dynamic => @pool()
{
    self.heard.add(string::tformat("%s %s:%s", self.name, line.level, line.message));
}

<*
 @param [&in] self
 @param [&in] line
*>
fn void CallSites.write(&self, debug::Line* line) @dynamic => @pool()
{
    self.heard.add(string::tformat("%s:%d", line.file, line.line));
}

<*
 @param [&inout] self
 @param [&in] line
*>
fn void Outer.write(&self, debug::Line* line) @dynamic => self.lines++;

<* Run the body with a log that has no sink, and a `heard` for the sinks to fill. *>
macro @with_log(; @body(debug::Log* log, Heard* heard))
{
    Heard heard;
    heard.init();
    defer heard.free();
    debug::Log log;
    log.is_open = true; // Not `init`, so that the test does not write to the console.
    defer log.free();
    @body(&log, &heard);
}
