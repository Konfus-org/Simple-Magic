<*
 Input codes. Their names, for logging, come from reflection: `%s` on a code
 prints it, and `KeyCode::names` lists them all.
*>
module magic::input;

const usz MAX_CONTROLLERS = 8;

enum DeviceKind : char
{
    NONE,
    KEYBOARD,
    MOUSE,
    GAMEPAD,
}

enum ButtonCode : char
{
    NONE,
    MOUSE_LEFT,
    MOUSE_MIDDLE,
    MOUSE_RIGHT,
    MOUSE_X1,
    MOUSE_X2,
    GAMEPAD_SOUTH,
    GAMEPAD_EAST,
    GAMEPAD_WEST,
    GAMEPAD_NORTH,
    GAMEPAD_BACK,
    GAMEPAD_GUIDE,
    GAMEPAD_START,
    GAMEPAD_LEFT_STICK,
    GAMEPAD_RIGHT_STICK,
    GAMEPAD_LEFT_SHOULDER,
    GAMEPAD_RIGHT_SHOULDER,
    GAMEPAD_DPAD_UP,
    GAMEPAD_DPAD_DOWN,
    GAMEPAD_DPAD_LEFT,
    GAMEPAD_DPAD_RIGHT,
}

enum KeyCode : char
{
    NONE,
    A, B, C, D, E, F, G, H, I, J, K, L, M, N, O, P, Q, R, S, T, U, V, W, X, Y, Z,
    NUM_0, NUM_1, NUM_2, NUM_3, NUM_4, NUM_5, NUM_6, NUM_7, NUM_8, NUM_9,
    F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12,
    ESCAPE,
    TAB,
    CAPS_LOCK,
    SPACE,
    ENTER,
    BACKSPACE,
    LEFT_SHIFT,
    RIGHT_SHIFT,
    LEFT_CONTROL,
    RIGHT_CONTROL,
    LEFT_ALT,
    RIGHT_ALT,
    LEFT_SUPER,
    RIGHT_SUPER,
    GRAVE,
    MINUS,
    EQUALS,
    LEFT_BRACKET,
    RIGHT_BRACKET,
    BACKSLASH,
    SEMICOLON,
    APOSTROPHE,
    COMMA,
    PERIOD,
    SLASH,
    INSERT,
    DELETE,
    HOME,
    END,
    PAGE_UP,
    PAGE_DOWN,
    UP,
    DOWN,
    LEFT,
    RIGHT,
    PRINT_SCREEN,
    SCROLL_LOCK,
    PAUSE,
    NUM_LOCK,
    NUMPAD_0, NUMPAD_1, NUMPAD_2, NUMPAD_3, NUMPAD_4,
    NUMPAD_5, NUMPAD_6, NUMPAD_7, NUMPAD_8, NUMPAD_9,
    NUMPAD_DIVIDE,
    NUMPAD_MULTIPLY,
    NUMPAD_MINUS,
    NUMPAD_PLUS,
    NUMPAD_ENTER,
    NUMPAD_PERIOD,
}

enum AxisCode : char
{
    NONE,
    MOUSE,
    MOUSE_WHEEL,
    LEFT_STICK,
    RIGHT_STICK,
    LEFT_TRIGGER,
    RIGHT_TRIGGER,
}

<*
 One frame's raw input, as the platform reports it: 0 for up, anything above
 for down (or how far, for analog). Fixed arrays, so a state copies by value
 and owns nothing.
*>
struct State
{
    float[KeyCode::len] keyboard;
    float[MAX_CONTROLLERS * ButtonCode::len] buttons;
    float[MAX_CONTROLLERS * AxisCode::len] analog;
}

<*
 Where a controller's button sits in a flat, controller-major array.

 @pure
*>
macro usz button_index(usz controller, ButtonCode button) => controller * ButtonCode::len + button.ordinal;

<*
 Where a controller's axis sits in a flat, controller-major array.

 @pure
*>
macro usz axis_index(usz controller, AxisCode axis) => controller * AxisCode::len + axis.ordinal;
