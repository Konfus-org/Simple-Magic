<* Tests of the input: what is down in this frame, and what was down. *>
module magic::tests::platform;
import magic;

// --- Constants and faults ---

const maths::Size SCREEN = { 640, 480 };

// --- Public API ---

fn void the_read_of_a_frame_gets_the_screen_of_that_frame() @test
{
    platform::Input input = { .api.read = &read_screen };

    input.update(SCREEN);

    test::eq(input.mouse_wheel(), 640.0f);
}

fn void a_key_down_this_frame_is_pressed() @test
{
    platform::Input history = after_frames({ key_down(SPACE) });

    bool pressed = history.is_key_pressed(SPACE);

    test::eq(pressed, true);
}

fn void a_key_up_this_frame_is_not_pressed() @test
{
    platform::Input history = after_frames({ key_down(SPACE), {} });

    bool pressed = history.is_key_pressed(SPACE);

    test::eq(pressed, false);
}

fn void another_key_down_is_not_this_key_pressed() @test
{
    platform::Input history = after_frames({ key_down(A) });

    bool pressed = history.is_key_pressed(SPACE);

    test::eq(pressed, false);
}

fn void a_key_down_last_frame_was_pressed() @test
{
    platform::Input history = after_frames({ key_down(SPACE), {} });

    bool was_pressed = history.was_key_pressed(SPACE);

    test::eq(was_pressed, true);
}

fn void a_key_let_go_this_frame_is_released() @test
{
    platform::Input history = after_frames({ key_down(SPACE), {} });

    bool released = history.is_key_released(SPACE);

    test::eq(released, true);
}

fn void a_key_never_pressed_is_not_released() @test
{
    platform::Input history = after_frames({ {}, {} });

    bool released = history.is_key_released(SPACE);

    test::eq(released, false);
}

fn void a_key_held_down_is_not_released() @test
{
    platform::Input history = after_frames({ key_down(SPACE), key_down(SPACE) });

    bool released = history.is_key_released(SPACE);

    test::eq(released, false);
}

fn void a_key_let_go_last_frame_was_released() @test
{
    platform::Input history = after_frames({ key_down(SPACE), {}, {} });

    bool was_released = history.was_key_released(SPACE);

    test::eq(was_released, true);
}

fn void a_button_is_pressed_on_its_own_controller() @test
{
    platform::Input history = after_frames({ button_down(3, GAMEPAD_SOUTH) });

    bool pressed = history.is_button_pressed(GAMEPAD_SOUTH, 3);

    test::eq(pressed, true);
}

fn void a_button_is_not_pressed_on_other_controllers() @test
{
    platform::Input history = after_frames({ button_down(3, GAMEPAD_SOUTH) });

    bool pressed = history.is_button_pressed(GAMEPAD_SOUTH, 0);

    test::eq(pressed, false);
}

fn void a_controller_past_the_last_has_nothing_pressed() @test
{
    platform::Input history = after_frames({ button_down(platform::MAX_CONTROLLERS - 1, GAMEPAD_SOUTH) });

    bool pressed = history.is_button_pressed(GAMEPAD_SOUTH, platform::MAX_CONTROLLERS);

    test::eq(pressed, false);
}

fn void a_button_let_go_this_frame_is_released() @test
{
    platform::Input history = after_frames({ button_down(0, MOUSE_LEFT), {} });

    bool released = history.is_button_released(MOUSE_LEFT);

    test::eq(released, true);
}

fn void tilt_reads_the_axis_this_frame() @test
{
    platform::InputState state;
    state.analog[platform::axis_index(1, LEFT_TRIGGER)] = 0.5;
    platform::Input history = after_frames({ state });

    float tilt = history.axis_value(LEFT_TRIGGER, 1);

    test::eq(tilt, 0.5f);
}

fn void the_mouse_position_is_in_window_pixels() @test
{
    platform::Input history = after_frames({ mouse_at(30, 12) });

    maths::Vector2 position = history.mouse_position();

    test::eq(position, (maths::Vector2){ 30, 12 });
}

fn void the_mouse_delta_is_the_move_since_last_frame() @test
{
    platform::Input history = after_frames({ mouse_at(10, 10), mouse_at(15, 8) });

    maths::Vector2 delta = history.mouse_delta();

    test::eq(delta, (maths::Vector2){ 5, -2 });
}

fn void a_window_with_no_width_puts_the_mouse_at_the_origin() @test
{
    platform::Input history = after_frames({ mouse_at(30, 12) }, {});

    maths::Vector2 position = history.mouse_position();

    test::eq(position, (maths::Vector2){ 0, 0 });
}

fn void the_mouse_wheel_reads_its_axis_this_frame() @test
{
    platform::InputState state;
    state.analog[platform::axis_index(0, MOUSE_WHEEL)] = -2;
    platform::Input history = after_frames({ state });

    float wheel = history.mouse_wheel();

    test::eq(wheel, -2f);
}

fn void a_button_down_last_frame_was_pressed() @test
{
    platform::Input history = after_frames({ button_down(0, MOUSE_LEFT), {} });

    bool pressed = history.was_button_pressed(MOUSE_LEFT);

    test::eq(pressed, true);
}

fn void a_button_down_only_this_frame_was_not_pressed() @test
{
    platform::Input history = after_frames({ {}, button_down(0, MOUSE_LEFT) });

    bool pressed = history.was_button_pressed(MOUSE_LEFT);

    test::eq(pressed, false);
}

fn void a_button_let_go_last_frame_was_released() @test
{
    platform::Input history = after_frames({ button_down(0, MOUSE_LEFT), {}, {} });

    bool released = history.was_button_released(MOUSE_LEFT);

    test::eq(released, true);
}

fn void a_button_let_go_this_frame_was_not_released() @test
{
    platform::Input history = after_frames({ button_down(0, MOUSE_LEFT), {} });

    bool released = history.was_button_released(MOUSE_LEFT);

    test::eq(released, false);
}

fn void an_input_with_the_default_table_reads_no_key() @test
{
    platform::Input input = { .api = platform::INPUT_DEFAULTS };
    input.history[0] = key_down(SPACE);

    input.update(SCREEN);

    test::eq(input.is_key_pressed(SPACE), false);
}

fn void an_update_keeps_the_last_frame() @test
{
    platform::Input input = { .api = platform::INPUT_DEFAULTS };
    input.history[0] = key_down(SPACE);

    input.update(SCREEN);

    test::eq(input.was_key_pressed(SPACE), true);
}

fn void a_key_that_was_up_last_frame_was_not_pressed() @test
{
    platform::Input history = after_frames({ {}, key_down(SPACE) });

    test::eq(history.was_key_pressed(SPACE), false);
}

fn void only_a_key_let_go_last_frame_was_released() @test
{
    test::eq(after_frames({ {}, {}, {} }).was_key_released(SPACE), false);
    test::eq(after_frames({ key_down(SPACE), key_down(SPACE), {} }).was_key_released(SPACE), false);
    test::eq(after_frames({ {}, key_down(SPACE), {} }).was_key_released(SPACE), false);
}

fn void only_a_button_let_go_this_frame_is_released() @test
{
    platform::InputState down = button_down(1, GAMEPAD_SOUTH);
    test::eq(after_frames({ down, {} }).is_button_released(GAMEPAD_SOUTH, 1), true);
    test::eq(after_frames({ down, {} }).is_button_released(GAMEPAD_SOUTH, 0), false);
    test::eq(after_frames({ down, down }).is_button_released(GAMEPAD_SOUTH, 1), false);
    test::eq(after_frames({ {}, {} }).is_button_released(GAMEPAD_SOUTH, 1), false);
}

fn void the_buttons_of_the_last_frame_are_kept() @test
{
    platform::InputState down = button_down(1, GAMEPAD_SOUTH);
    test::eq(after_frames({ down, {} }).was_button_pressed(GAMEPAD_SOUTH, 1), true);
    test::eq(after_frames({ {}, down }).was_button_pressed(GAMEPAD_SOUTH, 1), false);
    test::eq(after_frames({ down, {}, {} }).was_button_released(GAMEPAD_SOUTH, 1), true);
    test::eq(after_frames({ down, down, {} }).was_button_released(GAMEPAD_SOUTH, 1), false);
    test::eq(after_frames({ {}, {}, {} }).was_button_released(GAMEPAD_SOUTH, 1), false);
}

fn void an_axis_belongs_to_its_controller() @test
{
    platform::InputState state;
    state.analog[platform::AxisCode::len + platform::AxisCode.MOUSE_WHEEL.ordinal] = 0.5;

    platform::Input history = after_frames({ state });

    test::eq(history.axis_value(MOUSE_WHEEL, 1), 0.5f);
    test::eq(history.axis_value(MOUSE_WHEEL, 0), 0.0f);
    test::eq(history.axis_value(MOUSE_WHEEL, platform::MAX_CONTROLLERS), 0.0f);
}

// --- Private API ---

<*
 @param [&in] input
 @param [&out] out
*>
fn void read_frame(platform::Input* input, platform::InputState* out) => *out = *(platform::InputState*)input.backend;

<*
 @param [&in] input
 @param [&out] out
*>
fn void read_screen(platform::Input* input, platform::InputState* out)
{
    *out = {};
    out.analog[platform::axis_index(0, MOUSE_WHEEL)] = input.screen.width;
}

<* Gives the input after one frame for each state, the oldest first. *>
fn platform::Input after_frames(platform::InputState[] frames, maths::Size screen = SCREEN)
{
    platform::Input input = { .api.read = &read_frame };
    foreach (&frame : frames)
    {
        input.backend = frame;
        input.update(screen);
    }
    return input;
}

fn platform::InputState key_down(platform::KeyCode key)
{
    platform::InputState state;
    state.keyboard[key.ordinal] = 1;
    return state;
}

fn platform::InputState button_down(usz controller, platform::ButtonCode button)
{
    platform::InputState state;
    state.buttons[platform::button_index(controller, button)] = 1;
    return state;
}

fn platform::InputState mouse_at(float x, float y)
{
    platform::InputState state;
    state.analog[platform::axis_index(0, MOUSE)] = platform::pack_mouse_pos(x, y, SCREEN.width);
    return state;
}
