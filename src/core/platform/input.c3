<* The input of the last three frames, the questions that a program asks about it, and the function that reads it. *>
module magic::platform;
import magic;

const usz HISTORY = 3;

// The default reads no key, so an app with no platform gem has no input.
const platform::InputApi INPUT_DEFAULTS = {
    .read = fn(input, out)
{
    *out = {};
},
};

<*
 @param [&inout] input
 @param [&out] out
*>
alias ReadInputFn = fn void(platform::Input* input, platform::InputState* out);

<* The input of one frame: 0 for a key that is up, and more than 0 for a key that is down or an axis that is tilted. *>
struct InputState
{
    // Fixed arrays, so that a copy of a state owns nothing.
    float[platform::KeyCode::len] keyboard;
    float[MAX_CONTROLLERS* platform::ButtonCode::len] buttons;
    float[MAX_CONTROLLERS* platform::AxisCode::len] analog;
}

<* The functions of the input. *>
struct InputApi
{
    platform::ReadInputFn read; // Copy the keys, the buttons and the axes of this frame into `out`.
}

<* The input of the last frames. *>
struct Input
{
    platform::InputApi api;
    platform::InputState[HISTORY] rows; // Row 0 is this frame, row 1 is the last frame.
    maths::Size screen;
    void* backend; // The data of the implementation.
}

<*
 Gives the index of a button of a controller in `InputState.buttons`.

 @pure
*>
macro usz button_index(
    usz controller,
    platform::ButtonCode button
) => controller * platform::ButtonCode::len + button.ordinal;

<*
 Gives the index of an axis of a controller in `InputState.analog`.

 @pure
*>
macro usz axis_index(usz controller, platform::AxisCode axis) => controller * platform::AxisCode::len + axis.ordinal;

<*
 Moves each frame back by one row and reads the input of this frame.

 @param [&inout] self
*>
fn void Input.update(&self, maths::Size screen)
{
    for (usz row = HISTORY - 1; row > 0; row--) self.rows[row] = self.rows[row - 1];
    self.api.read(self, &self.rows[0]);
    self.screen = screen;
}

<* @param [&in] self *>
fn bool Input.is_key_pressed(&self, platform::KeyCode key) => key_at(self, 0, key) > 0;

<* @param [&in] self *>
fn bool Input.was_key_pressed(&self, platform::KeyCode key) => key_at(self, 1, key) > 0;

<* @param [&in] self *>
fn bool Input.is_key_released(&self, platform::KeyCode key) => key_at(self, 0, key) <= 0 && key_at(self, 1, key) > 0;

<* @param [&in] self *>
fn bool Input.was_key_released(&self, platform::KeyCode key) => key_at(self, 1, key) <= 0 && key_at(self, 2, key) > 0;

<* @param [&in] self *>
fn bool Input.is_button_pressed(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => controller < MAX_CONTROLLERS && button_at(self, 0, controller, button) > 0;

<* @param [&in] self *>
fn bool Input.was_button_pressed(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => controller < MAX_CONTROLLERS && button_at(self, 1, controller, button) > 0;

<* @param [&in] self *>
fn bool Input.is_button_released(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => controller < MAX_CONTROLLERS && button_at(
    self,
    0,
    controller,
    button
) <= 0 && button_at(self, 1, controller, button) > 0;

<* @param [&in] self *>
fn bool Input.was_button_released(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => controller < MAX_CONTROLLERS && button_at(
    self,
    1,
    controller,
    button
) <= 0 && button_at(self, 2, controller, button) > 0;

<*
 Gives the tilt of `axis` in this frame.

 @param [&in] self
*>
fn float Input.tilt(
    &self,
    platform::AxisCode axis,
    usz controller = 0
) => controller < MAX_CONTROLLERS ? self.rows[0].analog[axis_index(controller, axis)] : 0;

<*
 Gives the position of the mouse in this frame, in window pixels.

 @param [&in] self
*>
fn float[<2>] Input.mouse_position(
    &self
) => unpack_mouse_pos(self.rows[0].analog[axis_index(0, MOUSE)], self.screen.width);

<*
 Gives the movement of the mouse since the last frame.

 @param [&in] self
*>
fn float[<2>] Input.mouse_delta(&self)
{
    usz slot = axis_index(0, MOUSE);
    return unpack_mouse_pos(
        self.rows[0].analog[slot],
        self.screen.width
    ) - unpack_mouse_pos(self.rows[1].analog[slot], self.screen.width);
}

<*
 Gives the steps of the mouse wheel in this frame.

 @param [&in] self
*>
fn float Input.mouse_wheel(&self) => self.rows[0].analog[axis_index(0, MOUSE_WHEEL)];

<*
 Packs a position into one axis value, as the index of its pixel.

 @pure
*>
fn float pack_mouse_pos(float x, float y, uint screen_width) => y * screen_width + x;

module magic::platform @private;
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
fn float key_at(platform::Input* self, usz row, platform::KeyCode key) => self.rows[row].keyboard[key.ordinal];

<* @param [&in] self *>
fn float button_at(
    platform::Input* self,
    usz row,
    usz controller,
    platform::ButtonCode button
) => self.rows[row].buttons[button_index(controller, button)];
