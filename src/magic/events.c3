<*
 Events: fire-now or queue-for-end-of-frame messages between the engine,
 its gems and the app.

 An event carries its payload by value in a union, so a queued event owns its
 data outright: no boxes, no payload ring, nothing to free.
*>
module magic::events;
import std::collections::list, magic, magic::memory, magic::commands, magic::input, magic::image;

enum EventCode : uint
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
	COMMAND_SENT,
}

struct WindowResizeEvent
{
	Size size;
}

struct InputDeviceEvent
{
	InputDeviceKind kind;
}

struct InputPressEvent
{
	KeyCode key;
	ButtonCode button;
}

struct MouseMoveEvent
{
	float x, y;
	float delta_x, delta_y;
}

<* Which member is live is told by the event's code. *>
union EventData
{
	WindowResizeEvent resize;
	InputDeviceEvent device;
	InputPressEvent press;
	MouseMoveEvent move;
	Cmd command;
	void* user;
}

struct Event
{
	EventCode code;
	EventData data;
}

<*
 Answer true to mark the event handled, which stops it travelling further.

 @param [&in] evt
*>
alias EventHandler = fn bool(void* listener, void* sender, Event* evt);

struct Registration
{
	void* listener;
	EventHandler handler;
}

struct Queued
{
	void* sender;
	Event event;
}

struct EventRegistry
{
	List{Registration}[EventCode::len] by_code;
	List{Registration} catch_all;
	List{Queued} queue;
}

EventRegistry* active @private;

<*
 Register and fire into `events` from now on; null disables both.

 @param [inout] events : "null disables registering and firing"
*>
fn void use(EventRegistry* events) => active = events;
fn EventRegistry* current() => active;

<* @param [&inout] self *>
fn void EventRegistry.init(&self)
{
	Allocator allocator = memory::allocator(EVENT);
	foreach (&list : self.by_code) list.init(allocator, 0);
	self.catch_all.init(allocator, 0);
	self.queue.init(allocator, 0);
}

<* @param [&inout] self *>
fn void EventRegistry.free(&self)
{
	foreach (&list : self.by_code) list.free();
	self.catch_all.free();
	self.queue.free();
}

<*
 Drop every listener whose handler lies in the image based at `base`.

 @param [&inout] self
 @return "how many were dropped"
*>
fn sz EventRegistry.forget_image(&self, void* base)
{
	sz dropped = self.catch_all.remove_using_test(&handler_in_image, &base);
	foreach (&list : self.by_code) dropped += list.remove_using_test(&handler_in_image, &base);
	return dropped;
}

<*
 Hear `code` events. Listeners hear in registration order.

 @require active != null : "no event registry is in use"
 @require [handler] handler != null
*>
fn void listen(EventCode code, void* listener, EventHandler handler)
{
	active.by_code[code.ordinal].push({ listener, handler });
}

<*
 Hear every event, ahead of any listener for a particular code.

 @require active != null : "no event registry is in use"
 @require [handler] handler != null
*>
fn void listen_any(void* listener, EventHandler handler)
{
	active.catch_all.push({ listener, handler });
}

fn void unlisten(EventCode code, void* listener, EventHandler handler)
{
	if (active) remove_registration(&active.by_code[code.ordinal], listener, handler);
}

fn void unlisten_any(void* listener, EventHandler handler)
{
	if (active) remove_registration(&active.catch_all, listener, handler);
}

<*
 Deliver `evt` now: catch-all listeners first, then the code's own, stopping
 at the first that handles it.

 @return "true if a listener handled it"
*>
fn bool fire(void* sender, Event evt)
{
	if (!active) return false;
	foreach (r : active.catch_all)
	{
		if (r.handler(r.listener, sender, &evt)) return true;
	}
	foreach (r : active.by_code[evt.code.ordinal])
	{
		if (r.handler(r.listener, sender, &evt)) return true;
	}
	return false;
}

<*
 Deliver `evt` at the end of the frame, in order.

 @require active != null : "no event registry is in use to queue into"
*>
fn void queue(void* sender, Event evt)
{
	active.queue.push({ sender, evt });
}

<* Fire everything queued, oldest first, including anything queued while doing so. *>
fn void process_queue()
{
	if (!active) return;
	while (try queued = active.queue.pop_first())
	{
		fire(queued.sender, queued.event);
	}
}

<* @param [&in] r *>
fn bool handler_in_image(Registration* r, any base) @private => image::in_image((void*)r.handler, base);

<* @param [&inout] list *>
fn void remove_registration(List{Registration}* list, void* listener, EventHandler handler) @private
{
	foreach (i, r : *list)
	{
		if (r.listener != listener || r.handler != handler) continue;
		list.remove_at(i);
		return;
	}
}
