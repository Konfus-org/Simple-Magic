<* The log: where the level macros send their lines. *>
module magic::tests::log;
import magic, magic::tests::support;

<* The running test's `Heard`, while it listens. *>
Heard* listening;

fn void hear(log::Level level, String file, int line, String message)
{
	if (!listening) return;
	@pool() { listening.add(string::tformat("first %s:%s", level, message)); };
}

fn void hear_second(log::Level level, String file, int line, String message)
{
	if (!listening) return;
	@pool() { listening.add(string::tformat("second %s", message)); };
}

fn void hear_third(log::Level level, String file, int line, String message)
{
	if (!listening) return;
	@pool() { listening.add(string::tformat("third %s", message)); };
}

fn void hear_call_site(log::Level level, String file, int line, String message)
{
	if (!listening) return;
	@pool() { listening.add(string::tformat("%s:%d", file, line)); };
}

<* Run the body with a fresh log in use and `heard` listening to it. *>
macro @with_log(; @body(Log* test_log, Heard* heard))
{
	Heard heard;
	heard.init();
	defer heard.free();
	listening = &heard;
	defer listening = null;

	support::@reset_ambient_after_test();
	Log test_log;
	test_log.init();
	defer test_log.free();
	log::use(&test_log);
	defer log::use(null);

	@body(&test_log, &heard);
}

fn void a_logger_hears_the_level_and_message() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);

		log::error("value %d", 42);

		test::eq(heard.at(0), "first ERROR:value 42");
	};
}

fn void loggers_hear_in_registration_order() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.register(&hear_second);

		log::error("x");

		test::eq(heard.at(0), "first ERROR:x");
		test::eq(heard.at(1), "second x");
	};
}

fn void an_unregistered_logger_stops_hearing() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.unregister(&hear);

		log::error("x");

		test::eq(heard.len(), 0);
	};
}

fn void unregistering_keeps_the_other_loggers_in_order() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.register(&hear_second);
		test_log.register(&hear_third);
		test_log.unregister(&hear);

		log::error("x");

		test::eq(heard.at(0), "second x");
		test::eq(heard.at(1), "third x");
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

fn void the_level_macros_report_their_call_site() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear_call_site);

		log::error("here"); int line = $$LINE;

		test::eq(heard.at(0), string::tformat("log_test.c3:%d", line));
	};
}

fn void at_reports_the_call_site_it_is_given() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear_call_site);

		log::at(WARN, "elsewhere.c", 7, "relayed");

		test::eq(heard.at(0), "elsewhere.c:7");
	};
}

fn void at_logs_at_the_level_it_is_given() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);

		log::at(WARN, "elsewhere.c", 7, "[%s] %s", "SDL", "hi");

		test::eq(heard.at(0), "first WARN:[SDL] hi");
	};
}

fn void forgetting_its_image_silences_a_logger() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.forget_image(support::this_image());

		log::error("x");

		test::eq(heard.len(), 0);
	};
}

fn void forgetting_another_image_keeps_a_logger() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.forget_image(support::another_image());

		log::error("x");

		test::eq(heard.len(), 1);
	};
}

fn void forget_image_answers_how_many_loggers_it_dropped() @test
{
	@with_log(; Log* test_log, Heard* heard)
	{
		test_log.register(&hear);
		test_log.register(&hear_second);

		sz dropped = test_log.forget_image(support::this_image());

		test::eq(dropped, 2);
	};
}
