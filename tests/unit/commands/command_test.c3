<* Tests of the names of a command. *>
module magic::tests::commands;
import magic;

fn void a_command_is_named_by_its_name() @test
{
    commands::Command command = { .name = "greet", .short_name = "g" };

    bool named = command.is_named("greet");

    test::eq(named, true);
}

fn void a_command_is_named_by_its_short_name() @test
{
    commands::Command command = { .name = "greet", .short_name = "g" };

    bool named = command.is_named("g");

    test::eq(named, true);
}

fn void a_command_is_not_named_by_part_of_its_name() @test
{
    commands::Command command = { .name = "greet", .short_name = "g" };

    bool named = command.is_named("gre");

    test::eq(named, false);
}

fn void a_command_with_no_short_name_is_not_named_by_an_empty_name() @test
{
    commands::Command command = { .name = "greet" };

    bool named = command.is_named("");

    test::eq(named, false);
}
