<* Window modes, as the command line names them. *>
module magic::tests::platform;
import magic;

fn void a_window_mode_is_found_by_its_name() @test
{
	WindowMode? mode = platform::window_mode_named("FULLSCREEN");

	test::eq(mode ?? WindowMode.WINDOWED, WindowMode.FULLSCREEN);
}

fn void a_window_mode_is_found_in_any_letter_case() @test
{
	WindowMode? mode = platform::window_mode_named("fullScreen");

	test::eq(mode ?? WindowMode.WINDOWED, WindowMode.FULLSCREEN);
}

fn void a_name_that_is_no_window_mode_is_not_found() @test
{
	WindowMode? mode = platform::window_mode_named("sideways");

	test::@error(mode, NOT_FOUND);
}

fn void part_of_a_window_modes_name_is_not_found() @test
{
	WindowMode? mode = platform::window_mode_named("full");

	test::@error(mode, NOT_FOUND);
}
