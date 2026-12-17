<*
 Input queries over the last three frames of platform input: row 0 is this
 frame, row 1 the last, row 2 the one before. The app owns one and updates it
 every frame: `app.input.is_key_pressed(SPACE)`.
*>
module magic::input;
import magic;

const usz HISTORY = 3;

struct InputHistory
{
	InputState[HISTORY] rows;
	Size screen;
}

<*
 Shift the history back a frame and take `state` as this frame's.

 @param [&inout] self
 @param [&in] state
*>
fn void InputHistory.update(&self, InputState* state, Size screen)
{
	for (usz row = HISTORY - 1; row > 0; row--) self.rows[row] = self.rows[row - 1];
	self.rows[0] = *state;
	self.screen = screen;
}

<*
 Forget all input, as if nothing had ever been pressed.

 @param [&out] self
*>
fn void InputHistory.reset(&self) => *self = {};

<* @param [&in] self *>
fn bool InputHistory.is_key_pressed(&self, KeyCode key) => self.key_at(0, key) > 0;
<* @param [&in] self *>
fn bool InputHistory.was_key_pressed(&self, KeyCode key) => self.key_at(1, key) > 0;
<* @param [&in] self *>
fn bool InputHistory.is_key_released(&self, KeyCode key) => self.key_at(0, key) <= 0 && self.key_at(1, key) > 0;
<* @param [&in] self *>
fn bool InputHistory.was_key_released(&self, KeyCode key) => self.key_at(1, key) <= 0 && self.key_at(2, key) > 0;

<* @param [&in] self *>
fn bool InputHistory.is_button_pressed(&self, ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && self.button_at(0, controller, button) > 0;
<* @param [&in] self *>
fn bool InputHistory.was_button_pressed(&self, ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && self.button_at(1, controller, button) > 0;
<* @param [&in] self *>
fn bool InputHistory.is_button_released(&self, ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && self.button_at(0, controller, button) <= 0 && self.button_at(1, controller, button) > 0;
<* @param [&in] self *>
fn bool InputHistory.was_button_released(&self, ButtonCode button, usz controller = 0)
	=> controller < MAX_CONTROLLERS && self.button_at(1, controller, button) <= 0 && self.button_at(2, controller, button) > 0;

<*
 How far `axis` is tilted this frame.

 @param [&in] self
*>
fn float InputHistory.tilt(&self, AxisCode axis, usz controller = 0)
	=> controller < MAX_CONTROLLERS ? self.rows[0].analog[axis_index(controller, axis)] : 0;

<*
 The mouse position this frame, in window pixels.

 @param [&in] self
*>
fn float[<2>] InputHistory.mouse_position(&self)
	=> unpack_mouse_pos(self.rows[0].analog[axis_index(0, MOUSE)], self.screen.width);

<*
 How far the mouse moved since last frame.

 @param [&in] self
*>
fn float[<2>] InputHistory.mouse_delta(&self)
{
	usz slot = axis_index(0, MOUSE);
	return unpack_mouse_pos(self.rows[0].analog[slot], self.screen.width)
		- unpack_mouse_pos(self.rows[1].analog[slot], self.screen.width);
}

<*
 Wheel steps this frame.

 @param [&in] self
*>
fn float InputHistory.mouse_wheel(&self) => self.rows[0].analog[axis_index(0, MOUSE_WHEEL)];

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

<* @param [&in] self *>
fn float InputHistory.key_at(&self, usz row, KeyCode key) => self.rows[row].keyboard[key.ordinal];
<* @param [&in] self *>
fn float InputHistory.button_at(&self, usz row, usz controller, ButtonCode button)
	=> self.rows[row].buttons[button_index(controller, button)];
