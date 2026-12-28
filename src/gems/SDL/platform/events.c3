<* SDL events as engine events. *>
module sdl_platform @private;
import sdl3, magic;

// --- Public API ---

<*
 Queues each SDL event that the engine has a code for.

 @param [&inout] gem
*>
fn void on_poll_events(gems::Gem* gem)
{
    Sdl* sdl = gem.state; // Not the backend of the window, which a different gem can replace.
    sdl3::Event event;
    while (sdl3::poll_event(&event))
    {
        if (event.type == MOUSE_WHEEL) sdl.wheel_steps += event.wheel.y;
        events::Event translated;
        if (sdl.translate(&event, &translated))
        {
            gem.owner.events.queue(null, translated);
        }
    }
}

// --- Methods and internal helpers ---

<*
 Makes the engine event of an SDL event, and stops the window on a quit.

 @param [&inout] self
 @param [&in] event
 @param [&out] out
 @return "false if the engine has no code for the event"
*>
fn bool Sdl.translate(&self, sdl3::Event* event, events::Event* out)
{
    switch (event.type)
    {
        case QUIT:
        case WINDOW_CLOSE_REQUESTED:
            self.running = false;
            *out = { .code = APP_QUITING };
        case WINDOW_SHOWN:
            *out = { .code = WINDOW_OPENED };
        case WINDOW_DESTROYED:
            *out = { .code = WINDOW_CLOSED };
        case WINDOW_MINIMIZED:
            *out = { .code = WINDOW_MINIMIZED };
        case WINDOW_RESIZED:
            maths::Size size = { (uint)event.window.data1, (uint)event.window.data2 };
            *out = { .code = WINDOW_RESIZED, .data.resize.size = size };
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
                .data.press = { .key = self.key_from_scancode(event.key.scancode), .button = NONE },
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
