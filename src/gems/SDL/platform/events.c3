<* SDL events as engine events. *>
module sdl_platform @private;
import sdl3, magic;

// --- Private API ---

<* @param [&inout] gem *>
fn void on_update(gems::Gem* gem)
{
    Sdl* sdl = gem.state; // Not the backend of the window, which a different gem can replace.
    sdl3::Event event;
    while (sdl3::poll_event(&event))
    {
        if (event.type == MOUSE_WHEEL) sdl.wheel_steps += event.wheel.y;
        sdl.translate(&event, &gem.app.events);
    }
}

<*
 Queues the engine event of an SDL event, if there is one, and stops the window on a quit.

 @param [&inout] self
 @param [&in] event
 @param [&inout] events
*>
fn void Sdl.translate(&self, sdl3::Event* event, events::Registry* events)
{
    switch (event.type)
    {
        case QUIT:
        case WINDOW_CLOSE_REQUESTED:
            self.is_running = false;
            events.queue(null, (events::AppQuit){});
        case WINDOW_SHOWN:
            events.queue(null, (events::WindowOpened){});
        case WINDOW_DESTROYED:
            events.queue(null, (events::WindowClosed){});
        case WINDOW_MINIMIZED:
            events.queue(null, (events::WindowMinimized){});
        case WINDOW_RESIZED:
            maths::Size size = { (uint)event.window.data1, (uint)event.window.data2 };
            events.queue(null, (events::WindowResize){ size });
        case KEYBOARD_ADDED:
            events.queue(null, (events::DeviceConnected){ KEYBOARD });
        case KEYBOARD_REMOVED:
            events.queue(null, (events::DeviceDisconnected){ KEYBOARD });
        case MOUSE_ADDED:
            events.queue(null, (events::DeviceConnected){ MOUSE });
        case MOUSE_REMOVED:
            events.queue(null, (events::DeviceDisconnected){ MOUSE });
        case KEY_DOWN:
            events.queue(null, (events::InputPress){ self.key_from_scancode(event.key.scancode), NONE });
        case KEY_UP:
            events.queue(null, (events::InputRelease){ self.key_from_scancode(event.key.scancode), NONE });
        case MOUSE_BUTTON_DOWN:
            events.queue(null, (events::InputPress){ NONE, button_from_mouse(event.button.button) });
        case MOUSE_BUTTON_UP:
            events.queue(null, (events::InputRelease){ NONE, button_from_mouse(event.button.button) });
        case MOUSE_MOTION:
            events::MouseMove move = { event.motion.x, event.motion.y, event.motion.xrel, event.motion.yrel };
            events.queue(null, move);
        default:
            break;
    }
}
