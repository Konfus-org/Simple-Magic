<* Events: messages that fire now or wait in a queue for the end of the frame. *>
module magic::events;
import magic;

// --- Types ---

// An event is a value of any type, and its type says which event it is. A gem adds an event with a type of its own. One
// with nothing to say is a `char`, because C3 has no empty struct.

typedef AppExitRequest = char;

typedef AppQuit = char;

typedef WindowOpened = char;

typedef WindowClosed = char;

typedef WindowMinimized = char;

struct WindowResize
{
    maths::Size size;
}

struct DeviceConnected
{
    platform::DeviceKind kind;
}

struct DeviceDisconnected
{
    platform::DeviceKind kind;
}

<* One of the two is NONE. *>
struct InputPress
{
    platform::KeyCode key;
    platform::ButtonCode button;
}

<* One of the two is NONE. *>
struct InputRelease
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

<* An event of any type, for a listener that hears each one. *>
struct Event
{
    String type; // The name of its type, with its module. Not owned.
    void* data; // Not owned.
}

<*
 @param [&inout] listener : "the value that the hook was registered with"
 @param [in] sender
 @param [&in] evt : "an `events::Event` for a hook that hears each event"
 @return "true if the hook handled the event, which stops the event"
*>
alias ListenerHook <Listener, Evt> = fn bool(Listener* listener, void* sender, Evt* evt);

<*
 A `ListenerHook` with no types, because one list holds the hooks of all the listeners. `events::registration` makes it.

 @param [&inout] listener
 @param [in] sender
 @param [&in] evt
*>
alias Hook = fn bool(void* listener, void* sender, void* evt);

// --- Public API ---

<*
 Gives the event if it is of the type `$Type`:

     if (try resize = evt.try_as(events::WindowResize)) app.log.info("%d wide", resize.size.width);

 @param [&in] self
 @return "not owned, valid until the hook returns"
 @return? NOT_FOUND
*>
macro Event.try_as(&self, $Type)
{
    if (self.type != $Type::cname) return NOT_FOUND~;
    return ($Type*)self.data;
}
