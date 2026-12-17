<*
 Input queries over the last three frames of platform input: row 0 is this
 frame, row 1 the last, row 2 the one before.
*>
module magic::input;
import magic;

const usz HISTORY = 3;

struct InputHistory
{
	InputState[HISTORY] rows;
	Size screen;
}

InputHistory own_history @private;
InputHistory* history @private = &own_history;

<* The history in use. A gem's copy of this module is pointed at the host's. *>
fn InputHistory* current() => history;
<* @param [inout] input : "null for this image's own" *>
fn void use(InputHistory* input) => history = input ?: &own_history;

<*
 Shift the history back a frame and take `state` as this frame's.

 @param [&in] state
*>
fn void update(InputState* state, Size screen)
{
	for (usz row = HISTORY - 1; row > 0; row--) history.rows[row] = history.rows[row - 1];
	history.rows[0] = *state;
	history.screen = screen;
}

<* Forget all input, as if nothing had ever been pressed. *>
fn void reset() => *history = {};

fn bool is_key_pressed(KeyCode key) => key_at(0, key) > 0;
fn bool was_key_pressed(KeyCode key) => key_at(1, key) > 0;
fn bool is_key_released(KeyCode key) => key_at(0, key) <= 0 && key_at(1, key) > 0;
fn bool was_key_released(KeyCode key) => key_at(1, key) <= 0 && key_at(2, key) > 0;

fn bool is_button_pressed(ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && button_at(0, controller, button) > 0;
fn bool was_button_pressed(ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && button_at(1, controller, button) > 0;
fn bool is_button_released(ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && button_at(0, controller, button) <= 0 && button_at(1, controller, button) > 0;
fn bool was_button_released(ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && button_at(1, controller, button) <= 0 && button_at(2, controller, button) > 0;

<* How far `axis` is tilted this frame. *>
fn float tilt(AxisCode axis, usz controller = 0)
	=> controller < MAX_CONTROLLERS ? history.rows[0].analog[axis_index(controller, axis)] : 0;

<* The mouse position this frame, in window pixels. *>
fn float[<2>] mouse_position() => unpack_mouse_pos(history.rows[0].analog[axis_index(0, MOUSE)], history.screen.width);

<* How far the mouse moved since last frame. *>
fn float[<2>] mouse_delta()
{
	usz slot = axis_index(0, MOUSE);
	return unpack_mouse_pos(history.rows[0].analog[slot], history.screen.width)
		- unpack_mouse_pos(history.rows[1].analog[slot], history.screen.width);
}

<* Wheel steps this frame. *>
fn float mouse_wheel() => history.rows[0].analog[axis_index(0, MOUSE_WHEEL)];

<*
 Packs a position into one axis value: row-major pixel index.

 @pure
*>
fn float pack_mouse_pos(float x, float y, uint screen_width) => y * screen_width + x;

<*
 The inverse of pack_mouse_pos, with integer division to match it.
 A zero width has no coordinates, so gives the origin.

 @pure
*>
fn float[<2>] unpack_mouse_pos(float packed, uint screen_width)
{
	if (screen_width == 0) return {};
	uint index = (uint)packed;
	return { (float)(index % screen_width), (float)(index / screen_width) };
}

fn float key_at(usz row, KeyCode key) @private => history.rows[row].keyboard[key.ordinal];
fn float button_at(usz row, usz controller, ButtonCode button) @private
	=> history.rows[row].buttons[button_index(controller, button)];
