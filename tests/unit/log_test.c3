module magic::tests::log;
import magic, magic::tests::support;

<* The running test's `Heard`, while it listens. *>
Heard* listening;

fn void hear(LogLevel level, String file, int line, String message)
{
	if (!listening) return;
	@pool() { listening.add(string::tformat("%s:%s", level, message)); };
}

fn void hear_twice(LogLevel level, String file, int line, String message)
{
	if (!listening) return;
	@pool() { listening.add(string::tformat("again:%s", message)); };
}

<* Run the body with a fresh log in use and `heard` listening to it. *>
macro @with_log(; @body(Log* test_log, Heard* heard))
{
	Heard heard;
	heard.init();
	defer heard.free();
	listening = &heard;
	defer listening = null;

	Log test_log;
	test_log.init();
	defer test_log.free();
	log::use(&test_log);
	defer log::use(null);

	@body(&test_log, &heard);
}

fn void loggers_hear_in_registration_order() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.register(&hear_twice);
		log::error("value %d", 42);

		test::eq(heard.len(), 2);
		test::eq(heard.at(0), "ERROR:value 42");
		test::eq(heard.at(1), "again:value 42");
	};
}

fn void unregistered_loggers_stop_hearing() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.register(&hear_twice);
		test_log.unregister(&hear);
		log::error("once");

		test::eq(heard.len(), 1);
		test::eq(heard.at(0), "again:once");
	};
}

fn void no_log_in_use_is_silence() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		log::use(null);
		log::error("nobody hears this");
		test::eq(heard.len(), 0);
	};
}

fn void at_relays_an_explicit_call_site() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		log::at(WARN, "elsewhere.c", 7, "[%s] %s", "SDL", "hi");
		test::eq(heard.at(0), "WARN:[SDL] hi");
	};
}
