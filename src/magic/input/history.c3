<* The input of the last three frames, and the questions that a program asks about it. *>
module magic::input;
import magic;

const usz HISTORY = 3;

<* The input of the last frames. *>
struct History
{
    State[HISTORY] rows; // Row 0 is this frame, row 1 is the last frame.
    Size screen;
}

<*
 Moves each frame back by one row and copies `state` into the row of this frame.

 @param [&inout] self
 @param [&in] state
*>
fn void History.update(&self, State* state, Size screen)
{
    for (usz row = HISTORY - 1; row > 0; row--) self.rows[row] = self.rows[row - 1];
    self.rows[0] = *state;
    self.screen = screen;
}

<* @param [&in] self *>
fn bool History.is_key_pressed(&self, KeyCode key) => key_at(self, 0, key) > 0;

<* @param [&in] self *>
fn bool History.was_key_pressed(&self, KeyCode key) => key_at(self, 1, key) > 0;

<* @param [&in] self *>
fn bool History.is_key_released(&self, KeyCode key) => key_at(self, 0, key) <= 0 && key_at(self, 1, key) > 0;

<* @param [&in] self *>
fn bool History.was_key_released(&self, KeyCode key) => key_at(self, 1, key) <= 0 && key_at(self, 2, key) > 0;

<* @param [&in] self *>
fn bool History.is_button_pressed(&self, ButtonCode button, usz controller = 0)
    => controller < MAX_CONTROLLERS && button_at(self, 0, controller, button) > 0;

<* @param [&in] self *>
fn bool History.was_button_pressed(&self, ButtonCode button, usz controller = 0)
    => controller < MAX_CONTROLLERS && button_at(self, 1, controller, button) > 0;

<* @param [&in] self *>
fn bool History.is_button_released(&self, ButtonCode button, usz controller = 0)
    => controller < MAX_CONTROLLERS && button_at(self, 0, controller, button) <= 0
    && button_at(self, 1, controller, button) > 0;

<* @param [&in] self *>
fn bool History.was_button_released(&self, ButtonCode button, usz controller = 0)
    => controller < MAX_CONTROLLERS && button_at(self, 1, controller, button) <= 0
    && button_at(self, 2, controller, button) > 0;

<*
 Gives the tilt of `axis` in this frame.

 @param [&in] self
*>
fn float History.tilt(&self, AxisCode axis, usz controller = 0)
    => controller < MAX_CONTROLLERS ? self.rows[0].analog[axis_index(controller, axis)] : 0;

<*
 Gives the position of the mouse in this frame, in window pixels.

 @param [&in] self
*>
fn float[<2>] History.mouse_position(&self)
    => unpack_mouse_pos(self.rows[0].analog[axis_index(0, MOUSE)], self.screen.width);

<*
 Gives the movement of the mouse since the last frame.

 @param [&in] self
*>
fn float[<2>] History.mouse_delta(&self)
{
    usz slot = axis_index(0, MOUSE);
    return unpack_mouse_pos(self.rows[0].analog[slot], self.screen.width)
        - unpack_mouse_pos(self.rows[1].analog[slot], self.screen.width);
}

<*
 Gives the steps of the mouse wheel in this frame.

 @param [&in] self
*>
fn float History.mouse_wheel(&self) => self.rows[0].analog[axis_index(0, MOUSE_WHEEL)];

<*
 Packs a position into one axis value, as the index of its pixel.

 @pure
*>
fn float pack_mouse_pos(float x, float y, uint screen_width) => y * screen_width + x;

module magic::input @private;
import magic;

<*
 Gives the position that `pack_mouse_pos` packed, or the origin for a width of 0.

 @pure
*>
fn float[<2>] unpack_mouse_pos(float packed, uint screen_width)
{
    if (screen_width == 0) return {};
    uint index = (uint)packed;
    return { (float)(index % screen_width), (float)(index / screen_width) };
}

<* @param [&in] self *>
fn float key_at(History* self, usz row, KeyCode key) => self.rows[row].keyboard[key.ordinal];

<* @param [&in] self *>
fn float button_at(History* self, usz row, usz controller, ButtonCode button)
    => self.rows[row].buttons[button_index(controller, button)];
