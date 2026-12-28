<* The input of one frame, as the platform reports it. *>
module magic::input;

<* The input of one frame: 0 for a key that is up, and more than 0 for a key that is down or an axis that is tilted. *>
struct State
{
    // Fixed arrays, so that a copy of a state owns nothing.
    float[KeyCode::len] keyboard;
    float[MAX_CONTROLLERS * ButtonCode::len] buttons;
    float[MAX_CONTROLLERS * AxisCode::len] analog;
}

<*
 Gives the index of a button of a controller in `State.buttons`.

 @pure
*>
macro usz button_index(usz controller, ButtonCode button) => controller * ButtonCode::len + button.ordinal;

<*
 Gives the index of an axis of a controller in `State.analog`.

 @pure
*>
macro usz axis_index(usz controller, AxisCode axis) => controller * AxisCode::len + axis.ordinal;
