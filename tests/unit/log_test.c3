module magic::tests::log;
import std::collections::list, magic;

// Explicitly on the heap: an uninitialised List would fall back to the temp
// allocator, and log::write runs its loggers inside its own @pool.
List{String} heard = list::ONHEAP{String};

fn void hear(LogLevel level, String file, int line, String message)
{
	heard.push(string::format(mem, "%s:%s", level, message));
}

fn void hear_twice(LogLevel level, String file, int line, String message)
{
	heard.push(string::format(mem, "again:%s", message));
}

fn void clear_heard()
{
	foreach (s : heard) s.free(mem);
	heard.free();
}

fn void loggers_hear_in_registration_order() @test
{
	Log test_log;
	test_log.init();
	defer test_log.free();
	log::use(&test_log);
	defer log::use(null);
	defer clear_heard();

	log::register(&hear);
	log::register(&hear_twice);
	log::error("value %d", 42);

	test::eq(heard.len(), 2);
	test::eq(heard[0], "ERROR:value 42");
	test::eq(heard[1], "again:value 42");
}

fn void unregistered_loggers_stop_hearing() @test
{
	Log test_log;
	test_log.init();
	defer test_log.free();
	log::use(&test_log);
	defer log::use(null);
	defer clear_heard();

	log::register(&hear);
	log::register(&hear_twice);
	log::unregister(&hear);
	log::error("once");

	test::eq(heard.len(), 1);
	test::eq(heard[0], "again:once");
}

fn void no_log_in_use_is_silence() @test
{
	defer clear_heard();
	log::use(null);
	log::error("nobody hears this");
	test::eq(heard.len(), 0);
}

fn void at_relays_an_explicit_call_site() @test
{
	Log test_log;
	test_log.init();
	defer test_log.free();
	log::use(&test_log);
	defer log::use(null);
	defer clear_heard();

	log::register(&hear);
	log::at(WARN, "elsewhere.c", 7, "[%s] %s", "SDL", "hi");
	test::eq(heard[0], "WARN:[SDL] hi");
}
