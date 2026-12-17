<* The command registry, and the command line it runs. *>
module magic::tests::commands;
import std::collections::list, magic, magic::tests::support;

<* A handler's record of the commands it took. *>
struct Taken
{
	usz count;
	commands::Code code;
	String[] args; // The last command's, a view into what was run.
	bool takes;    // Answer: handled.
}

<*
 @param [&inout] listener : "a Taken"
 @param [&in] cmd
*>
fn bool take(void* listener, Cmd* cmd)
{
	Taken* taken = listener;
	taken.count++;
	taken.code = cmd.code;
	taken.args = cmd.args;
	return taken.takes;
}

<* Run the body with a fresh registry, `taken` bound to `code`. *>
macro @with_handler(commands::Code code; @body(commands::Registry* registry, Taken* taken))
{
	commands::Registry registry;
	registry.init();
	defer registry.free();
	Taken taken = { .takes = true };
	registry.bind(code, &taken, &take);
	@body(&registry, &taken);
}

fn void a_bound_handler_runs_for_its_command() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* taken)
	{
		registry.run({ .code = NAME });

		test::eq(taken.count, (usz)1);
	};
}

fn void a_bound_handler_does_not_run_for_other_commands() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* taken)
	{
		registry.run({ .code = HELP });

		test::eq(taken.count, (usz)0);
	};
}

fn void run_answers_true_when_a_handler_took_the_command() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* taken)
	{
		bool took = registry.run({ .code = NAME });

		test::eq(took, true);
	};
}

fn void run_answers_false_when_no_handler_is_bound() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* taken)
	{
		bool took = registry.run({ .code = WINDOW });

		test::eq(took, false);
	};
}

fn void a_taken_command_goes_no_further() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* first)
	{
		Taken second;
		registry.bind(NAME, &second, &take);

		registry.run({ .code = NAME });

		test::eq(second.count, (usz)0);
	};
}

fn void a_command_not_taken_goes_on_to_the_next_handler() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* first)
	{
		first.takes = false;
		Taken second;
		registry.bind(NAME, &second, &take);

		registry.run({ .code = NAME });

		test::eq(second.count, (usz)1);
	};
}

fn void unbind_stops_a_handler() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* taken)
	{
		registry.unbind(NAME, taken, &take);

		registry.run({ .code = NAME });

		test::eq(taken.count, (usz)0);
	};
}

fn void the_command_line_runs_a_command_by_its_long_name() @test
{
	@with_handler(WINDOW; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "--window" });

		test::eq(taken.count, (usz)1);
	};
}

fn void the_command_line_runs_a_command_by_its_first_letter() @test
{
	@with_handler(WINDOW; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "-w" });

		test::eq(taken.count, (usz)1);
	};
}

fn void a_command_takes_the_arguments_after_it() @test
{
	@with_handler(WINDOW; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "--window", "800", "600", "fullscreen" });

		test::eq(taken.args.len, 3);
		test::eq(taken.args[0], "800");
		test::eq(taken.args[2], "fullscreen");
	};
}

fn void a_command_takes_no_arguments_past_the_next_command() @test
{
	@with_handler(WINDOW; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "--window", "800", "--help" });

		test::eq(taken.args.len, 1);
	};
}

fn void every_command_on_the_line_runs() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* name)
	{
		Taken help = { .takes = true };
		registry.bind(HELP, &help, &take);

		registry.run_cmd_line({ "app", "-n", "Demo", "-h" });

		test::eq(name.count, (usz)1);
		test::eq(help.count, (usz)1);
	};
}

fn void command_names_are_lower_case() @test
{
	@with_handler(HELP; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "--HELP" });

		test::eq(taken.count, (usz)0);
	};
}

fn void part_of_a_name_is_not_a_command() @test
{
	@with_handler(HELP; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "--hel" });

		test::eq(taken.count, (usz)0);
	};
}

fn void the_program_name_is_not_a_command() @test
{
	@with_handler(HELP; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "--help" });

		test::eq(taken.count, (usz)0);
	};
}

fn void a_stray_argument_ends_the_command_line() @test
{
	@with_handler(HELP; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "stray", "--help" });

		test::eq(taken.count, (usz)0);
	};
}

fn void a_lone_dash_is_not_a_command() @test
{
	@with_handler(HELP; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "-", "--help" });

		test::eq(taken.count, (usz)0);
	};
}

fn void an_unknown_command_is_skipped() @test
{
	@with_handler(HELP; commands::Registry* registry, Taken* taken)
	{
		registry.run_cmd_line({ "app", "--bogus", "--help" });

		test::eq(taken.count, (usz)1);
	};
}

fn void forgetting_its_image_unbinds_a_handler() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* taken)
	{
		registry.forget_image(support::this_image());

		registry.run({ .code = NAME });

		test::eq(taken.count, (usz)0);
	};
}

fn void forgetting_another_image_keeps_a_handler() @test
{
	@with_handler(NAME; commands::Registry* registry, Taken* taken)
	{
		registry.forget_image(support::another_image());

		registry.run({ .code = NAME });

		test::eq(taken.count, (usz)1);
	};
}
