<* The input of the last three frames, the questions that a program asks about it, and the function that reads it. *>
module magic::platform;
import magic;

// --- Constants and faults ---

const usz HISTORY_LENGTH = 3;

// The default reads no key, so an app with no platform gem has no input.
const platform::InputApi INPUT_DEFAULTS = {
    .read = fn(input, out) { *out = {}; },
};

// --- Types ---

<* The input of one frame: 0 for a key that is up, and more than 0 for a key that is down or an axis that is tilted. *>
struct InputState
{
    // Fixed arrays, so that a copy of a state owns nothing.
    float[platform::KeyCode::len] keyboard;
    float[MAX_CONTROLLERS * platform::ButtonCode::len] buttons;
    float[MAX_CONTROLLERS * platform::AxisCode::len] analog;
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
    void* backend; // The data of the implementation.
    platform::InputState[HISTORY_LENGTH] history; // Row 0 is this frame, row 1 is the last frame.
    maths::Size screen;
}

<*
 @param [&inout] input
 @param [&out] out
*>
alias ReadInputFn = fn void(platform::Input* input, platform::InputState* out);

// --- Public API ---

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
 Packs a position into one axis value, as the index of its pixel.

 @pure
*>
fn float pack_mouse_pos(float x, float y, uint screen_width) => y * screen_width + x;

<*
 Moves each frame back by one row and reads the input of this frame.

 @param [&inout] self
*>
fn void Input.update(&self, maths::Size screen)
{
    for (usz row = HISTORY_LENGTH - 1; row > 0; row--)
    {
        self.history[row] = self.history[row - 1];
    }
    self.screen = screen; // Before the read, which packs the position of the mouse with it.
    self.api.read(self, &self.history[0]);
}

<* @param [&in] self *>
fn bool Input.is_key_pressed(&self, platform::KeyCode key) => self.key_at(0, key) > 0;

<* @param [&in] self *>
fn bool Input.was_key_pressed(&self, platform::KeyCode key) => self.key_at(1, key) > 0;

<* @param [&in] self *>
fn bool Input.is_key_released(&self, platform::KeyCode key) => self.key_at(0, key) <= 0 && self.key_at(1, key) > 0;

<* @param [&in] self *>
fn bool Input.was_key_released(&self, platform::KeyCode key) => self.key_at(1, key) <= 0 && self.key_at(2, key) > 0;

<* @param [&in] self *>
fn bool Input.is_button_pressed(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => self.button_at(0, controller, button) > 0;

<* @param [&in] self *>
fn bool Input.was_button_pressed(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => self.button_at(1, controller, button) > 0;

<* @param [&in] self *>
fn bool Input.is_button_released(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => self.button_at(0, controller, button) <= 0 && self.button_at(1, controller, button) > 0;

<* @param [&in] self *>
fn bool Input.was_button_released(
    &self,
    platform::ButtonCode button,
    usz controller = 0
) => self.button_at(1, controller, button) <= 0 && self.button_at(2, controller, button) > 0;

<*
 Gives the tilt of `axis` in this frame.

 @param [&in] self
*>
fn float Input.axis_value(
    &self,
    platform::AxisCode axis,
    usz controller = 0
) => controller < MAX_CONTROLLERS ? self.history[0].analog[axis_index(controller, axis)] : 0;

<*
 Gives the position of the mouse in this frame, in window pixels.

 @param [&in] self
*>
fn maths::Vector2 Input.mouse_position(&self) => self.mouse_at(0);

<*
 Gives the movement of the mouse since the last frame.

 @param [&in] self
*>
fn maths::Vector2 Input.mouse_delta(&self) => self.mouse_at(0) - self.mouse_at(1);

<*
 Gives the steps of the mouse wheel in this frame.

 @param [&in] self
*>
fn float Input.mouse_wheel(&self) => self.history[0].analog[axis_index(0, MOUSE_WHEEL)];

// --- Private API ---

module magic::platform @private;
import magic;

<* @param [&in] self *>
fn float Input.key_at(&self, usz row, platform::KeyCode key) => self.history[row].keyboard[key.ordinal];

<*
 Gives the value of a button in a row, or 0 for a controller that is out of range.

 @param [&in] self
*>
fn float Input.button_at(
    &self,
    usz row,
    usz controller,
    platform::ButtonCode button
) => controller < MAX_CONTROLLERS ? self.history[row].buttons[button_index(controller, button)] : 0;

<* @param [&in] self *>
fn maths::Vector2 Input.mouse_at(
    &self,
    usz row
) => unpack_mouse_pos(self.history[row].analog[axis_index(0, MOUSE)], self.screen.width);

<*
 Gives the position that `pack_mouse_pos` packed, or the origin for a width of 0.

 @pure
*>
fn maths::Vector2 unpack_mouse_pos(float packed, uint screen_width)
{
    if (screen_width == 0) return {};
    uint index = (uint)packed;
    return { (float)(index % screen_width), (float)(index / screen_width) };
}
