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
	List{Queued} pending; // Queued for the end of the frame.
}

<* @param [&inout] self *>
fn void EventRegistry.init(&self)
{
	Allocator allocator = memory::allocator(EVENT);
	foreach (&list : self.by_code) list.init(allocator, 0);
	self.catch_all.init(allocator, 0);
	self.pending.init(allocator, 0);
}

<* @param [&inout] self *>
fn void EventRegistry.free(&self)
{
	foreach (&list : self.by_code) list.free();
	self.catch_all.free();
	self.pending.free();
}

<*
 Hear `code` events. Listeners hear in registration order.

 @param [&inout] self
 @require [handler] handler != null
*>
fn void EventRegistry.listen(&self, EventCode code, void* listener, EventHandler handler)
{
	self.by_code[code.ordinal].push({ listener, handler });
}

<*
 Hear every event, ahead of any listener for a particular code.

 @param [&inout] self
 @require [handler] handler != null
*>
fn void EventRegistry.listen_any(&self, void* listener, EventHandler handler)
{
	self.catch_all.push({ listener, handler });
}

<* @param [&inout] self *>
fn void EventRegistry.unlisten(&self, EventCode code, void* listener, EventHandler handler)
{
	remove_registration(&self.by_code[code.ordinal], listener, handler);
}

<* @param [&inout] self *>
fn void EventRegistry.unlisten_any(&self, void* listener, EventHandler handler)
{
	remove_registration(&self.catch_all, listener, handler);
}

<*
 Deliver `evt` now: catch-all listeners first, then the code's own, stopping
 at the first that handles it.

 @param [&in] self
 @return "true if a listener handled it"
*>
fn bool EventRegistry.fire(&self, void* sender, Event evt)
{
	foreach (r : self.catch_all)
	{
		if (r.handler(r.listener, sender, &evt)) return true;
	}
	foreach (r : self.by_code[evt.code.ordinal])
	{
		if (r.handler(r.listener, sender, &evt)) return true;
	}
	return false;
}

<*
 Deliver `evt` at the end of the frame, in order.

 @param [&inout] self
*>
fn void EventRegistry.queue(&self, void* sender, Event evt) => self.pending.push({ sender, evt });

<*
 Fire everything queued, oldest first, including anything queued while doing so.

 @param [&inout] self
*>
fn void EventRegistry.process_queue(&self)
{
	while (try queued = self.pending.pop_first())
	{
		self.fire(queued.sender, queued.event);
	}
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

module magic::events @private;
import std::collections::list, magic::image;

<* @param [&in] r *>
fn bool handler_in_image(Registration* r, any base) => image::in_image((void*)r.handler, base);

<* @param [&inout] list *>
fn void remove_registration(List{Registration}* list, void* listener, EventHandler handler)
{
	foreach (i, r : *list)
	{
		if (r.listener != listener || r.handler != handler) continue;
		list.remove_at(i);
		return;
	}
}
