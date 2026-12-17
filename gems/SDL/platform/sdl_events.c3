module sdl_platform;
import magic, sdl3;

<*
 The next SDL event the engine has a code for, translated. The payload
 travels inside the engine event by value, so there is no payload ring to
 keep alive between poll and processing.

 @param [&out] out
*>
fn bool poll_event(magic::events::Event* out)
{
	sdl3::Event event;
	while (sdl3::poll_event(&event))
	{
		if (event.type == MOUSE_WHEEL) note_wheel(event.wheel.x, event.wheel.y);
		magic::events::Event translated;
		if (!translate(&event, &translated)) continue;
		if (translated.code == APP_QUITING) stop_running();
		*out = translated;
		return true;
	}
	return false;
}

<*
 @param [&in] event
 @param [&out] out
*>
fn bool translate(sdl3::Event* event, magic::events::Event* out) @private
{
	switch (event.type)
	{
		case QUIT:
		case WINDOW_CLOSE_REQUESTED:
			*out = { .code = APP_QUITING };
		case WINDOW_SHOWN:
			*out = { .code = WINDOW_OPENED };
		case WINDOW_DESTROYED:
			*out = { .code = WINDOW_CLOSED };
		case WINDOW_MINIMIZED:
			*out = { .code = WINDOW_MINIMIZED };
		case WINDOW_RESIZED:
			*out = { .code = WINDOW_RESIZED, .data.resize.size = { (uint)event.window.data1, (uint)event.window.data2 } };
		case KEYBOARD_ADDED:
		case KEYBOARD_REMOVED:
			*out = {
				.code = event.type == KEYBOARD_ADDED ? INPUT_DEVICE_CONNECTED : INPUT_DEVICE_DISCONNECTED,
				.data.device.kind = KEYBOARD,
			};
		case MOUSE_ADDED:
		case MOUSE_REMOVED:
			*out = {
				.code = event.type == MOUSE_ADDED ? INPUT_DEVICE_CONNECTED : INPUT_DEVICE_DISCONNECTED,
				.data.device.kind = MOUSE,
			};
		case KEY_DOWN:
		case KEY_UP:
			*out = {
				.code = event.type == KEY_DOWN ? INPUT_PRESSED : INPUT_RELEASED,
				.data.press = { .key = key_from_scancode(event.key.scancode), .button = NONE },
			};
		case MOUSE_BUTTON_DOWN:
		case MOUSE_BUTTON_UP:
			*out = {
				.code = event.type == MOUSE_BUTTON_DOWN ? INPUT_PRESSED : INPUT_RELEASED,
				.data.press = { .key = NONE, .button = button_from_mouse(event.button.button) },
			};
		case MOUSE_MOTION:
			*out = {
				.code = INPUT_MOUSE_MOVED,
				.data.move = { event.motion.x, event.motion.y, event.motion.xrel, event.motion.yrel },
			};
		default:
			return false;
	}
	return true;
}
