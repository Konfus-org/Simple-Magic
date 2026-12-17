module magic::tests::input;
import magic;

fn void presses_and_releases_follow_the_history() @test
{
	InputHistory history;
	InputState frame;

	frame.keyboard[KeyCode.SPACE.ordinal] = 1;
	history.update(&frame, { 100, 100 });
	test::eq(history.is_key_pressed(SPACE), true);
	test::eq(history.was_key_pressed(SPACE), false);

	frame.keyboard[KeyCode.SPACE.ordinal] = 0;
	history.update(&frame, { 100, 100 });
	test::eq(history.is_key_pressed(SPACE), false);
	test::eq(history.is_key_released(SPACE), true);
	test::eq(history.was_key_pressed(SPACE), true);

	history.update(&frame, { 100, 100 });
	test::eq(history.is_key_released(SPACE), false);
	test::eq(history.was_key_released(SPACE), true);
}

fn void buttons_are_per_controller() @test
{
	InputHistory history;
	InputState frame;
	frame.buttons[input::button_index(3, GAMEPAD_SOUTH)] = 1;
	history.update(&frame, {});

	test::eq(history.is_button_pressed(GAMEPAD_SOUTH, 3), true);
	test::eq(history.is_button_pressed(GAMEPAD_SOUTH, 0), false);
	test::eq(history.is_button_pressed(GAMEPAD_SOUTH, input::MAX_CONTROLLERS), false);
}

fn void the_mouse_position_round_trips_through_one_axis() @test
{
	float packed = input::pack_mouse_pos(30, 12, 640);
	float[<2>] pos = input::unpack_mouse_pos(packed, 640);
	test::eq(pos.x, 30);
	test::eq(pos.y, 12);
	test::eq(input::unpack_mouse_pos(packed, 0), (float[<2>]){ 0, 0 });
}

fn void mouse_delta_is_this_frame_minus_last() @test
{
	InputHistory history;
	InputState frame;
	frame.analog[input::axis_index(0, MOUSE)] = input::pack_mouse_pos(10, 10, 100);
	history.update(&frame, { 100, 100 });
	frame.analog[input::axis_index(0, MOUSE)] = input::pack_mouse_pos(15, 8, 100);
	history.update(&frame, { 100, 100 });
	test::eq(history.mouse_delta(), (float[<2>]){ 5, -2 });
}
