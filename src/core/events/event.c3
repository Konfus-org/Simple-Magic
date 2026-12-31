<* Events: messages that fire now or wait in a queue for the end of the frame. *>
module magic::events;
import magic;

// --- Types ---

<* The kind of an event. *>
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
    ASSET_CHANGED,
}

struct WindowResize
{
    maths::Size size;
}

struct DeviceChange
{
    platform::DeviceKind kind;
}

struct Press
{
    platform::KeyCode key;
    platform::ButtonCode button;
}

struct MouseMove
{
    float x;
    float y;
    float delta_x;
    float delta_y;
}

<* What happened to the file of an asset. The registry of the assets already has the new state. *>
struct AssetChange
{
    ulong id;
    platform::FileChange change;
}

<* The payload of an event, where the code of the event says which member is set. *>
union Data
{
    events::WindowResize resize;
    events::DeviceChange device;
    events::Press press;
    events::MouseMove move;
    events::AssetChange asset;
    void* user;
}

<* A message between the engine, its gems and the program. *>
struct Event
{
    // The payload is in the event by value, so a queued event owns its data and has nothing to free.
    events::Data data;
    events::Code code;
}

<*
 @param [&inout] listener : "the value that the hook was registered with"
 @param [in] sender
 @param [&in] evt
 @return "true if the hook handled the event, which stops the event"
*>
alias ListenerHook <Listener> = fn bool(Listener* listener, void* sender, events::Event* evt);

<*
 A `ListenerHook` with no type, because one list holds the hooks of all the listeners. `Registry.register` makes it.

 @param [&inout] listener
 @param [in] sender
 @param [&in] evt
*>
alias Hook = fn bool(void* listener, void* sender, events::Event* evt);

// --- Public API ---

<* Gives `hook` no type, after the compiler made sure that it takes `listener`. *>
macro events::Hook untyped_hook(listener, hook)
{
    events::ListenerHook{$Typeof(*listener)} typed = hook;
    return (events::Hook)typed;
}
