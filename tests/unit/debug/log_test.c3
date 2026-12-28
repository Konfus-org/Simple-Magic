<* The log: where its level macros send their lines. *>
module magic::tests::debug;
import magic;

// --- Public API ---

fn void a_logger_hears_the_level_and_message() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

        log.error("value %d", 42);

        test::eq(heard.at(0), "first ERROR:value 42");
    };
}

fn void each_level_macro_logs_at_its_level() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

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
        log.register(&hear, heard);

        log.trace("t");
        log.verbose("v");
        log.debug("d");

        test::eq(
            heard.len(),
            (sz)debug::TRACE_ENABLED + (sz)debug::VERBOSE_ENABLED + (sz)debug::DEBUG_ENABLED
        );
    };
}

fn void loggers_hear_in_registration_order() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);
        log.register(&hear_second, heard);

        log.error("x");

        test::eq(heard.at(0), "first ERROR:x");
        test::eq(heard.at(1), "second x");
    };
}

fn void an_unregistered_logger_stops_hearing() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

        log.unregister(&hear);
        log.error("x");

        test::eq(heard.len(), 0);
    };
}

fn void unregistering_hands_back_what_the_logger_was_registered_with() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

        void* context = log.unregister(&hear);

        test::eq(context, (void*)heard);
    };
}

fn void unregistering_a_logger_that_is_not_registered_hands_back_nothing() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

        void* context = log.unregister(&hear_second);

        test::eq(context, null);
    };
}

fn void unregistering_keeps_the_other_loggers_in_order() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);
        log.register(&hear_second, heard);
        log.register(&hear_third, heard);

        log.unregister(&hear);
        log.error("x");

        test::eq(heard.at(0), "second x");
        test::eq(heard.at(1), "third x");
    };
}

fn void the_level_macros_report_their_call_site() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear_call_site, heard);

        int line = $$LINE + 1;
        log.error("here");

        test::eq(heard.at(0), string::tformat("log_test.c3:%d", line));
    };
}

fn void at_reports_the_call_site_it_is_given() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear_call_site, heard);

        log.at(WARN, "elsewhere.c", 7, "relayed");

        test::eq(heard.at(0), "elsewhere.c:7");
    };
}

fn void at_logs_at_the_level_it_is_given() @test
{
    @with_log(; debug::Log* log, Heard* heard)
    {
        log.register(&hear, heard);

        log.at(WARN, "elsewhere.c", 7, "[%s] %s", "SDL", "hi");

        test::eq(heard.at(0), "first WARN:[SDL] hi");
    };
}

// --- Private API ---

<* @param [&inout] context : "a Heard" *>
fn void hear(void* context, debug::Level level, String file, int line, String message)
{
    @pool()
    {
        ((Heard*)context).add(string::tformat("first %s:%s", level, message));
    };
}

<* @param [&inout] context : "a Heard" *>
fn void hear_second(void* context, debug::Level level, String file, int line, String message)
{
    @pool()
    {
        ((Heard*)context).add(string::tformat("second %s", message));
    };
}

<* @param [&inout] context : "a Heard" *>
fn void hear_third(void* context, debug::Level level, String file, int line, String message)
{
    @pool()
    {
        ((Heard*)context).add(string::tformat("third %s", message));
    };
}

<* @param [&inout] context : "a Heard" *>
fn void hear_call_site(void* context, debug::Level level, String file, int line, String message)
{
    @pool()
    {
        ((Heard*)context).add(string::tformat("%s:%d", file, line));
    };
}

<* Run the body with a log nothing is registered with yet, and a `heard` to register loggers with. *>
macro @with_log(; @body(debug::Log* log, Heard* heard))
{
    Heard heard;
    heard.init();
    defer heard.free();
    debug::Log log;
    log.init(mem);
    defer log.free();
    @body(&log, &heard);
}
