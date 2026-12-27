<* The keyboard, mouse and controller state from SDL. *>
module sdl_platform;
import magic, sdl3;

<* @param [&in] self *>
fn KeyCode Sdl.key_from_scancode(&self, uint scancode)
{
    return scancode > 0 && scancode < sdl3::SCANCODE_COUNT ? self.key_for_scancode[scancode] : NONE;
}

fn ButtonCode button_from_mouse(char button)
{
    switch (button)
    {
        case sdl3::BUTTON_LEFT: return MOUSE_LEFT;
        case sdl3::BUTTON_MIDDLE: return MOUSE_MIDDLE;
        case sdl3::BUTTON_RIGHT: return MOUSE_RIGHT;
        case sdl3::BUTTON_X1: return MOUSE_X1;
        case sdl3::BUTTON_X2: return MOUSE_X2;
        default: return NONE;
    }
}

<*
 @param [&inout] self
 @param [&out] input
*>
fn void Sdl.gather_input(&self, input::State* input, uint screen_width)
{
    CInt key_count;
    bool* held = sdl3::get_keyboard_state(&key_count);
    foreach (i, scancode : self.scancode_for_key)
    {
        input.keyboard[i] = held && scancode && scancode < (uint)key_count && held[scancode] ? 1 : 0;
    }

    // Mouse buttons go in controller 0's row: there is only the one mouse.
    float x, y;
    uint buttons = sdl3::get_mouse_state(&x, &y);
    char[] sdl_buttons = {
        sdl3::BUTTON_LEFT, sdl3::BUTTON_MIDDLE, sdl3::BUTTON_RIGHT, sdl3::BUTTON_X1, sdl3::BUTTON_X2,
    };
    foreach (sdl_button : sdl_buttons)
    {
        usz index = input::button_index(0, button_from_mouse(sdl_button));
        input.buttons[index] = buttons & sdl3::button_mask(sdl_button) ? 1 : 0;
    }

    // A zero-width window has no coordinates to pack.
    input.analog[input::axis_index(0, MOUSE)] = screen_width ? input::pack_mouse_pos(x, y, screen_width) : 0;
    // One value per axis, so the vertical steps -- the usual wheel -- are it.
    input.analog[input::axis_index(0, MOUSE_WHEEL)] = self.wheel_steps;
    self.wheel_steps = 0;
}

<*
 Engine key to SDL scancode, and the inverse built from it so the two can
 never disagree. Runs of keys that SDL numbers consecutively are filled by
 offset from their first member. Done once, in on_load.

 @param [&inout] self
*>
fn void Sdl.map_keys(&self)
{
    map_run(self, KeyCode.A, KeyCode.Z, 4);
    map_run(self, KeyCode.NUM_1, KeyCode.NUM_9, 30);
    map(self, NUM_0, 39);
    map_run(self, KeyCode.F1, KeyCode.F12, 58);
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
    map_run(self, KeyCode.NUMPAD_1, KeyCode.NUMPAD_9, 89);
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

module sdl_platform @private;
import magic, sdl3;

<* @param [&inout] self *>
fn void map(Sdl* self, KeyCode key, uint scancode)
{
    self.scancode_for_key[key.ordinal] = scancode;
    self.key_for_scancode[scancode] = key;
}

<* @param [&inout] self *>
fn void map_run(Sdl* self, KeyCode first, KeyCode last, uint first_scancode)
{
    for (usz i = first.ordinal; i <= last.ordinal; i++)
    {
        map(self, KeyCode::from_ordinal(i), first_scancode + (uint)(i - first.ordinal));
    }
}
