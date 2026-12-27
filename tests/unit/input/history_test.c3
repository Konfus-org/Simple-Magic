<* The input history the app keeps: what is down now, and what was. *>
module magic::tests::input;
import magic;

const Size SCREEN = { 640, 480 };

<* The history after one frame per state, oldest first. *>
fn input::History after_frames(input::State[] frames)
{
    input::History history;
    foreach (&frame : frames) history.update(frame, SCREEN);
    return history;
}

fn input::State key_down(KeyCode key)
{
    input::State state;
    state.keyboard[key.ordinal] = 1;
    return state;
}

fn input::State button_down(usz controller, ButtonCode button)
{
    input::State state;
    state.buttons[input::button_index(controller, button)] = 1;
    return state;
}

fn input::State mouse_at(float x, float y)
{
    input::State state;
    state.analog[input::axis_index(0, MOUSE)] = input::pack_mouse_pos(x, y, SCREEN.width);
    return state;
}

fn void a_key_down_this_frame_is_pressed() @test
{
    input::History history = after_frames({ key_down(SPACE) });

    bool pressed = history.is_key_pressed(SPACE);

    test::eq(pressed, true);
}

fn void a_key_up_this_frame_is_not_pressed() @test
{
    input::History history = after_frames({ key_down(SPACE), {} });

    bool pressed = history.is_key_pressed(SPACE);

    test::eq(pressed, false);
}

fn void another_key_down_is_not_this_key_pressed() @test
{
    input::History history = after_frames({ key_down(A) });

    bool pressed = history.is_key_pressed(SPACE);

    test::eq(pressed, false);
}

fn void a_key_down_last_frame_was_pressed() @test
{
    input::History history = after_frames({ key_down(SPACE), {} });

    bool was_pressed = history.was_key_pressed(SPACE);

    test::eq(was_pressed, true);
}

fn void a_key_let_go_this_frame_is_released() @test
{
    input::History history = after_frames({ key_down(SPACE), {} });

    bool released = history.is_key_released(SPACE);

    test::eq(released, true);
}

fn void a_key_never_pressed_is_not_released() @test
{
    input::History history = after_frames({ {}, {} });

    bool released = history.is_key_released(SPACE);

    test::eq(released, false);
}

fn void a_key_held_down_is_not_released() @test
{
    input::History history = after_frames({ key_down(SPACE), key_down(SPACE) });

    bool released = history.is_key_released(SPACE);

    test::eq(released, false);
}

fn void a_key_let_go_last_frame_was_released() @test
{
    input::History history = after_frames({ key_down(SPACE), {}, {} });

    bool was_released = history.was_key_released(SPACE);

    test::eq(was_released, true);
}

fn void a_button_is_pressed_on_its_own_controller() @test
{
    input::History history = after_frames({ button_down(3, GAMEPAD_SOUTH) });

    bool pressed = history.is_button_pressed(GAMEPAD_SOUTH, 3);

    test::eq(pressed, true);
}

fn void a_button_is_not_pressed_on_other_controllers() @test
{
    input::History history = after_frames({ button_down(3, GAMEPAD_SOUTH) });

    bool pressed = history.is_button_pressed(GAMEPAD_SOUTH, 0);

    test::eq(pressed, false);
}

fn void a_controller_past_the_last_has_nothing_pressed() @test
{
    input::History history = after_frames({ button_down(input::MAX_CONTROLLERS - 1, GAMEPAD_SOUTH) });

    bool pressed = history.is_button_pressed(GAMEPAD_SOUTH, input::MAX_CONTROLLERS);

    test::eq(pressed, false);
}

fn void a_button_let_go_this_frame_is_released() @test
{
    input::History history = after_frames({ button_down(0, MOUSE_LEFT), {} });

    bool released = history.is_button_released(MOUSE_LEFT);

    test::eq(released, true);
}

fn void tilt_reads_the_axis_this_frame() @test
{
    input::State state;
    state.analog[input::axis_index(1, LEFT_TRIGGER)] = 0.5;
    input::History history = after_frames({ state });

    float tilt = history.tilt(LEFT_TRIGGER, 1);

    test::eq(tilt, 0.5f);
}

fn void the_mouse_position_is_in_window_pixels() @test
{
    input::History history = after_frames({ mouse_at(30, 12) });

    float[<2>] position = history.mouse_position();

    test::eq(position, (float[<2>]){ 30, 12 });
}

fn void the_mouse_delta_is_the_move_since_last_frame() @test
{
    input::History history = after_frames({ mouse_at(10, 10), mouse_at(15, 8) });

    float[<2>] delta = history.mouse_delta();

    test::eq(delta, (float[<2>]){ 5, -2 });
}

fn void a_window_with_no_width_puts_the_mouse_at_the_origin() @test
{
    input::History history;
    input::State state = mouse_at(30, 12);
    history.update(&state, {});

    float[<2>] position = history.mouse_position();

    test::eq(position, (float[<2>]){ 0, 0 });
}

fn void the_mouse_wheel_reads_its_axis_this_frame() @test
{
    input::State state;
    state.analog[input::axis_index(0, MOUSE_WHEEL)] = -2;
    input::History history = after_frames({ state });

    float wheel = history.mouse_wheel();

    test::eq(wheel, -2f);
}

fn void a_button_down_last_frame_was_pressed() @test
{
    input::History history = after_frames({ button_down(0, MOUSE_LEFT), {} });

    bool pressed = history.was_button_pressed(MOUSE_LEFT);

    test::eq(pressed, true);
}

fn void a_button_down_only_this_frame_was_not_pressed() @test
{
    input::History history = after_frames({ {}, button_down(0, MOUSE_LEFT) });

    bool pressed = history.was_button_pressed(MOUSE_LEFT);

    test::eq(pressed, false);
}

fn void a_button_let_go_last_frame_was_released() @test
{
    input::History history = after_frames({ button_down(0, MOUSE_LEFT), {}, {} });

    bool released = history.was_button_released(MOUSE_LEFT);

    test::eq(released, true);
}

fn void a_button_let_go_this_frame_was_not_released() @test
{
    input::History history = after_frames({ button_down(0, MOUSE_LEFT), {} });

    bool released = history.was_button_released(MOUSE_LEFT);

    test::eq(released, false);
}
