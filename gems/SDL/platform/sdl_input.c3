module sdl_platform;
import magic, sdl3;

float wheel_steps @private;
float wheel_sideways @private;
uint[KeyCode::len] scancode_for_key @private;
KeyCode[sdl3::SCANCODE_COUNT] key_for_scancode @private;
bool tables_built @private;

fn void note_wheel(float sideways, float steps)
{
	wheel_sideways += sideways;
	wheel_steps += steps;
}

fn KeyCode key_from_scancode(uint scancode)
{
	build_tables();
	return scancode > 0 && scancode < sdl3::SCANCODE_COUNT ? key_for_scancode[scancode] : NONE;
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

<* @param [&out] input *>
fn void gather_input(input::State* input, uint screen_width)
{
	build_tables();

	CInt key_count;
	bool* held = sdl3::get_keyboard_state(&key_count);
	foreach (i, scancode : scancode_for_key)
	{
		input.keyboard[i] = held && scancode && scancode < (uint)key_count && held[scancode] ? 1 : 0;
	}

	// Mouse buttons go in controller 0's row: there is only the one mouse.
	float x, y;
	uint buttons = sdl3::get_mouse_state(&x, &y);
	foreach (sdl_button : (char[]){ sdl3::BUTTON_LEFT, sdl3::BUTTON_MIDDLE, sdl3::BUTTON_RIGHT, sdl3::BUTTON_X1, sdl3::BUTTON_X2 })
	{
		input.buttons[input::button_index(0, button_from_mouse(sdl_button))] = buttons & sdl3::button_mask(sdl_button) ? 1 : 0;
	}

	// A zero-width window has no coordinates to pack.
	input.analog[input::axis_index(0, MOUSE)] = screen_width ? input::pack_mouse_pos(x, y, screen_width) : 0;
	// One value per axis, so the vertical steps -- the usual wheel -- are it.
	input.analog[input::axis_index(0, MOUSE_WHEEL)] = wheel_steps;
	wheel_steps = 0;
	wheel_sideways = 0;
}

<*
 Engine key to SDL scancode, and the inverse built from it so the two can
 never disagree. Runs of keys that SDL numbers consecutively are filled by
 offset from their first member.
*>
fn void build_tables() @private
{
	if (tables_built) return;
	tables_built = true;

	map_run(KeyCode.A, KeyCode.Z, 4);
	map_run(KeyCode.NUM_1, KeyCode.NUM_9, 30);
	map(NUM_0, 39);
	map_run(KeyCode.F1, KeyCode.F12, 58);
	map(ENTER, 40);
	map(ESCAPE, 41);
	map(BACKSPACE, 42);
	map(TAB, 43);
	map(SPACE, 44);
	map(MINUS, 45);
	map(EQUALS, 46);
	map(LEFT_BRACKET, 47);
	map(RIGHT_BRACKET, 48);
	map(BACKSLASH, 49);
	map(SEMICOLON, 51);
	map(APOSTROPHE, 52);
	map(GRAVE, 53);
	map(COMMA, 54);
	map(PERIOD, 55);
	map(SLASH, 56);
	map(CAPS_LOCK, 57);
	map(PRINT_SCREEN, 70);
	map(SCROLL_LOCK, 71);
	map(PAUSE, 72);
	map(INSERT, 73);
	map(HOME, 74);
	map(PAGE_UP, 75);
	map(DELETE, 76);
	map(END, 77);
	map(PAGE_DOWN, 78);
	map(RIGHT, 79);
	map(LEFT, 80);
	map(DOWN, 81);
	map(UP, 82);
	map(NUM_LOCK, 83);
	map(NUMPAD_DIVIDE, 84);
	map(NUMPAD_MULTIPLY, 85);
	map(NUMPAD_MINUS, 86);
	map(NUMPAD_PLUS, 87);
	map(NUMPAD_ENTER, 88);
	map_run(KeyCode.NUMPAD_1, KeyCode.NUMPAD_9, 89);
	map(NUMPAD_0, 98);
	map(NUMPAD_PERIOD, 99);
	map(LEFT_CONTROL, 224);
	map(LEFT_SHIFT, 225);
	map(LEFT_ALT, 226);
	map(LEFT_SUPER, 227);
	map(RIGHT_CONTROL, 228);
	map(RIGHT_SHIFT, 229);
	map(RIGHT_ALT, 230);
	map(RIGHT_SUPER, 231);
}

fn void map(KeyCode key, uint scancode) @private
{
	scancode_for_key[key.ordinal] = scancode;
	key_for_scancode[scancode] = key;
}

fn void map_run(KeyCode first, KeyCode last, uint first_scancode) @private
{
	for (usz i = first.ordinal; i <= last.ordinal; i++) map(KeyCode::from_ordinal(i), first_scancode + (uint)(i - first.ordinal));
}
