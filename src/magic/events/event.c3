<*
 Events: fire-now or queue-for-end-of-frame messages between the engine,
 its gems and the app.

 An event carries its payload by value in a union, so a queued event owns its
 data outright: no boxes, no payload ring, nothing to free.
*>
module magic::events;
import magic;

<*
 Answer true to mark the event handled, which stops it travelling further.

 @param [&in] evt
*>
alias Handler = fn bool(void* listener, void* sender, Event* evt);

enum Code : uint
{
    NONE,
    APP_INITIALIZED,
    APP_REQUEST_EXIT,
    APP_QUITING,
    WINDOW_OPENED,
    WINDOW_CLOSED,
    WINDOW_MINIMIZED,
    WINDOW_RESIZED,
    INPUT_DEVICE_CONNECTED,
    INPUT_DEVICE_DISCONNECTED,
    INPUT_PRESSED,
    INPUT_RELEASED,
    INPUT_MOUSE_MOVED,
}

struct WindowResize
{
    Size size;
}

struct DeviceChange
{
    input::DeviceKind kind;
}

struct Press
{
    KeyCode key;
    ButtonCode button;
}

struct MouseMove
{
    float x, y;
    float delta_x, delta_y;
}

<* Which member is live is told by the event's code. *>
union Data
{
    WindowResize resize;
    DeviceChange device;
    Press press;
    MouseMove move;
    void* user;
}

struct Event
{
    Code code;
    Data data;
}
