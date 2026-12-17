module magic::tests::commands;
import magic;

fn void scanner_splits_commands_and_their_arguments() @test
{
	String[] argv = { "app", "--window", "800", "600", "0", "-n", "Demo", "-h" };
	CmdScanner scanner = commands::scan(argv);
	String name;
	String[] args;

	test::eq(scanner.next(&name, &args), true);
	test::eq(name, "window");
	test::eq(args.len, 3);
	test::eq(args[2], "0");

	test::eq(scanner.next(&name, &args), true);
	test::eq(name, "n");
	test::eq(args.len, 1);
	test::eq(args[0], "Demo");

	test::eq(scanner.next(&name, &args), true);
	test::eq(name, "h");
	test::eq(args.len, 0);

	test::eq(scanner.next(&name, &args), false);
}

fn void the_first_non_command_ends_the_scan() @test
{
	String[] argv = { "app", "stray", "--help" };
	CmdScanner scanner = commands::scan(argv);
	String name;
	String[] args;
	test::eq(scanner.next(&name, &args), false);
}

fn void a_lone_dash_is_not_a_command() @test
{
	String[] argv = { "app", "-" };
	CmdScanner scanner = commands::scan(argv);
	String name;
	String[] args;
	test::eq(scanner.next(&name, &args), false);
}

fn void names_come_from_the_enum() @test
{
	test::eq(commands::match("help"), CmdCode.HELP);
	test::eq(commands::match("h"), CmdCode.HELP);
	test::eq(commands::match("window"), CmdCode.WINDOW);
	test::eq(commands::match("w"), CmdCode.WINDOW);
	test::eq(commands::match("dirs"), CmdCode.DIRS);
	test::eq(commands::match("HELP"), CmdCode.NONE);
	test::eq(commands::match("helpful"), CmdCode.NONE);
	test::eq(commands::match("x"), CmdCode.NONE);
	test::eq(commands::match("none"), CmdCode.NONE);
}

String last_name;

<* @param [&in] cmd *>
fn bool take_name(void* listener, Cmd* cmd)
{
	last_name = cmd.args[0];
	return true;
}

<* @param [&in] cmd *>
fn bool never(void* listener, Cmd* cmd)
{
	test::@check(false, "a handled command should not reach the next handler");
	return true;
}

fn void the_command_line_runs_bound_handlers() @test
{
	CmdRegistry registry;
	registry.init();
	defer registry.free();
	registry.bind(NAME, null, &take_name);
	registry.bind(NAME, null, &never);
	registry.run_cmd_line({ "app", "--name", "Hello" });
	test::eq(last_name, "Hello");

	registry.unbind(NAME, null, &take_name);
	registry.unbind(NAME, null, &never);
	test::eq(registry.run({ .code = NAME }), false);
}
