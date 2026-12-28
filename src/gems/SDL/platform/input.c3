<* The keyboard, mouse and controller state from SDL. *>
module sdl_platform;
import magic, sdl3;

module sdl_platform @private;
import magic, sdl3;

<* @param [&in] self *>
fn platform::KeyCode key_from_scancode(Sdl* self, uint scancode)
{
    return scancode > 0 && scancode < sdl3::SCANCODE_COUNT ? self.key_for_scancode[scancode] : NONE;
}

<* Gives the engine code of an SDL mouse button. *>
fn platform::ButtonCode button_from_mouse(char button)
{
    switch (button)
    {
        case sdl3::BUTTON_LEFT:   return MOUSE_LEFT;
        case sdl3::BUTTON_MIDDLE: return MOUSE_MIDDLE;
        case sdl3::BUTTON_RIGHT:  return MOUSE_RIGHT;
        case sdl3::BUTTON_X1:     return MOUSE_X1;
        case sdl3::BUTTON_X2:     return MOUSE_X2;
        default:                  return NONE;
    }
}

<*
 Copies the keyboard and the mouse of SDL into `out`.

 @param [&inout] input
 @param [&out] out
*>
fn void read_input(platform::Input* input, platform::InputState* out)
{
    Sdl* self = input.backend;
    // The position of the mouse packs with the width of the window.
    CInt width, height;
    if (self.window) sdl3::get_window_size(self.window, &width, &height);
    uint screen_width = (uint)width;
    CInt key_count;
    bool* held = sdl3::get_keyboard_state(&key_count);
    foreach (i, scancode : self.scancode_for_key)
    {
        out.keyboard[i] = held && scancode && scancode < (uint)key_count && held[scancode] ? 1 : 0;
    }

    // The mouse buttons go in the row of controller 0, because there is one mouse.
    float x, y;
    uint buttons = sdl3::get_mouse_state(&x, &y);
    char[] sdl_buttons = {
        sdl3::BUTTON_LEFT,
        sdl3::BUTTON_MIDDLE,
        sdl3::BUTTON_RIGHT,
        sdl3::BUTTON_X1,
        sdl3::BUTTON_X2,
    };
    foreach (sdl_button : sdl_buttons)
    {
        usz index = platform::button_index(0, button_from_mouse(sdl_button));
        out.buttons[index] = buttons & sdl3::button_mask(sdl_button) ? 1 : 0;
    }

    // A window with a width of 0 has no position to pack.
    out.analog[platform::axis_index(0, MOUSE)] = screen_width ? platform::pack_mouse_pos(x, y, screen_width) : 0;
    // An axis has one value, so the wheel gives its vertical steps.
    out.analog[platform::axis_index(0, MOUSE_WHEEL)] = self.wheel_steps;
    self.wheel_steps = 0;
}

<*
 Fills the table from engine key to SDL scancode, and the opposite table from it.

 @param [&inout] self
*>
fn void map_keys(Sdl* self)
{
    // The scancodes are from the USB HID usage table, which SDL uses (SDL_scancode.h).
    map_run(self, platform::KeyCode.A, platform::KeyCode.Z, 4);
    map_run(self, platform::KeyCode.NUM_1, platform::KeyCode.NUM_9, 30);
    map(self, NUM_0, 39);
    map_run(self, platform::KeyCode.F1, platform::KeyCode.F12, 58);
    map(self, ENTER, 40);
    map(self, ESCAPE, 41);
    map(self, BACKSPACE, 42);
    map(self, TAB, 43);
    map(self, SPACE, 44);
    map(self, MINUS, 45);
    map(self, EQUALS, 46);
    map(self, LEFT_BRACKET, 47);
    map(self, RIGHT_BRACKET, 48);
    map(self, BACKSLASH, 49);
    map(self, SEMICOLON, 51);
    map(self, APOSTROPHE, 52);
    map(self, GRAVE, 53);
    map(self, COMMA, 54);
    map(self, PERIOD, 55);
    map(self, SLASH, 56);
    map(self, CAPS_LOCK, 57);
    map(self, PRINT_SCREEN, 70);
    map(self, SCROLL_LOCK, 71);
    map(self, PAUSE, 72);
    map(self, INSERT, 73);
    map(self, HOME, 74);
    map(self, PAGE_UP, 75);
    map(self, DELETE, 76);
    map(self, END, 77);
    map(self, PAGE_DOWN, 78);
    map(self, RIGHT, 79);
    map(self, LEFT, 80);
    map(self, DOWN, 81);
    map(self, UP, 82);
    map(self, NUM_LOCK, 83);
    map(self, NUMPAD_DIVIDE, 84);
    map(self, NUMPAD_MULTIPLY, 85);
    map(self, NUMPAD_MINUS, 86);
    map(self, NUMPAD_PLUS, 87);
    map(self, NUMPAD_ENTER, 88);
    map_run(self, platform::KeyCode.NUMPAD_1, platform::KeyCode.NUMPAD_9, 89);
    map(self, NUMPAD_0, 98);
    map(self, NUMPAD_PERIOD, 99);
    map(self, LEFT_CONTROL, 224);
    map(self, LEFT_SHIFT, 225);
    map(self, LEFT_ALT, 226);
    map(self, LEFT_SUPER, 227);
    map(self, RIGHT_CONTROL, 228);
    map(self, RIGHT_SHIFT, 229);
    map(self, RIGHT_ALT, 230);
    map(self, RIGHT_SUPER, 231);
}

<* @param [&inout] self *>
fn void map(Sdl* self, platform::KeyCode key, uint scancode)
{
    self.scancode_for_key[key.ordinal] = scancode;
    self.key_for_scancode[scancode] = key;
}

<*
 Maps the keys from `first` to `last`, which have scancodes that follow each other.

 @param [&inout] self
*>
fn void map_run(Sdl* self, platform::KeyCode first, platform::KeyCode last, uint first_scancode)
{
    for (usz i = first.ordinal; i <= last.ordinal; i++)
    {
        map(self, platform::KeyCode::from_ordinal(i), first_scancode + (uint)(i - first.ordinal));
    }
}
