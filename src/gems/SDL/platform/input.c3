<* The keyboard, mouse and controller state from SDL. *>
module sdl_platform;
import magic, sdl3;

module sdl_platform @private;
import magic, sdl3;

<* @param [&in] self *>
fn platform::KeyCode Sdl.key_from_scancode(&self, uint scancode)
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
fn void Sdl.map_keys(&self)
{
    // The scancodes are from the USB HID usage table, which SDL uses (SDL_scancode.h).
    self.map_run(platform::KeyCode.A, platform::KeyCode.Z, 4);
    self.map_run(platform::KeyCode.NUM_1, platform::KeyCode.NUM_9, 30);
    self.map(NUM_0, 39);
    self.map_run(platform::KeyCode.F1, platform::KeyCode.F12, 58);
    self.map(ENTER, 40);
    self.map(ESCAPE, 41);
    self.map(BACKSPACE, 42);
    self.map(TAB, 43);
    self.map(SPACE, 44);
    self.map(MINUS, 45);
    self.map(EQUALS, 46);
    self.map(LEFT_BRACKET, 47);
    self.map(RIGHT_BRACKET, 48);
    self.map(BACKSLASH, 49);
    self.map(SEMICOLON, 51);
    self.map(APOSTROPHE, 52);
    self.map(GRAVE, 53);
    self.map(COMMA, 54);
    self.map(PERIOD, 55);
    self.map(SLASH, 56);
    self.map(CAPS_LOCK, 57);
    self.map(PRINT_SCREEN, 70);
    self.map(SCROLL_LOCK, 71);
    self.map(PAUSE, 72);
    self.map(INSERT, 73);
    self.map(HOME, 74);
    self.map(PAGE_UP, 75);
    self.map(DELETE, 76);
    self.map(END, 77);
    self.map(PAGE_DOWN, 78);
    self.map(RIGHT, 79);
    self.map(LEFT, 80);
    self.map(DOWN, 81);
    self.map(UP, 82);
    self.map(NUM_LOCK, 83);
    self.map(NUMPAD_DIVIDE, 84);
    self.map(NUMPAD_MULTIPLY, 85);
    self.map(NUMPAD_MINUS, 86);
    self.map(NUMPAD_PLUS, 87);
    self.map(NUMPAD_ENTER, 88);
    self.map_run(platform::KeyCode.NUMPAD_1, platform::KeyCode.NUMPAD_9, 89);
    self.map(NUMPAD_0, 98);
    self.map(NUMPAD_PERIOD, 99);
    self.map(LEFT_CONTROL, 224);
    self.map(LEFT_SHIFT, 225);
    self.map(LEFT_ALT, 226);
    self.map(LEFT_SUPER, 227);
    self.map(RIGHT_CONTROL, 228);
    self.map(RIGHT_SHIFT, 229);
    self.map(RIGHT_ALT, 230);
    self.map(RIGHT_SUPER, 231);
}

<* @param [&inout] self *>
fn void Sdl.map(&self, platform::KeyCode key, uint scancode)
{
    self.scancode_for_key[key.ordinal] = scancode;
    self.key_for_scancode[scancode] = key;
}

<*
 Maps the keys from `first` to `last`, which have scancodes that follow each other.

 @param [&inout] self
*>
fn void Sdl.map_run(&self, platform::KeyCode first, platform::KeyCode last, uint first_scancode)
{
    for (usz i = first.ordinal; i <= last.ordinal; i++)
    {
        self.map(platform::KeyCode::from_ordinal(i), first_scancode + (uint)(i - first.ordinal));
    }
}
