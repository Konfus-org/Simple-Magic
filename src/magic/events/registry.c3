<* Who listens to what, and the events queued for the end of the frame. *>
module magic::events;
import std::collections::list, magic;

struct Registration
{
	void* listener;
	Handler handler;
}

struct Queued
{
	void* sender;
	Event event;
}

struct Registry
{
	List{Registration}[Code::len] by_code;
	List{Registration} catch_all;
	List{Queued} pending; // Queued for the end of the frame.
}

<* @param [&inout] self *>
fn void Registry.init(&self)
{
	Allocator allocator = memory::allocator(EVENT);
	foreach (&list : self.by_code) list.init(allocator, 0);
	self.catch_all.init(allocator, 0);
	self.pending.init(allocator, 0);
}

<* @param [&inout] self *>
fn void Registry.free(&self)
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
fn void Registry.listen(&self, Code code, void* listener, Handler handler)
{
	self.by_code[code.ordinal].push({ listener, handler });
}

<*
 Hear every event, ahead of any listener for a particular code.

 @param [&inout] self
 @require [handler] handler != null
*>
fn void Registry.listen_any(&self, void* listener, Handler handler)
{
	self.catch_all.push({ listener, handler });
}

<* @param [&inout] self *>
fn void Registry.unlisten(&self, Code code, void* listener, Handler handler)
{
	remove_registration(&self.by_code[code.ordinal], listener, handler);
}

<* @param [&inout] self *>
fn void Registry.unlisten_any(&self, void* listener, Handler handler)
{
	remove_registration(&self.catch_all, listener, handler);
}

<*
 Deliver `evt` now: catch-all listeners first, then the code's own, stopping
 at the first that handles it.

 @param [&in] self
 @return "true if a listener handled it"
*>
fn bool Registry.fire(&self, void* sender, Event evt)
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
fn void Registry.queue(&self, void* sender, Event evt) => self.pending.push({ sender, evt });

<*
 Fire everything queued, oldest first, including anything queued while doing so.

 @param [&inout] self
*>
fn void Registry.process_queue(&self)
{
	while (try queued = self.pending.pop_first())
	{
		self.fire(queued.sender, queued.event);
	}
}

<*
 Drop every listener whose handler lies in the library based at `base`.

 @param [&inout] self
 @return "how many were dropped"
*>
fn sz Registry.forget_library(&self, void* base)
{
	sz dropped = self.catch_all.remove_using_test(&handler_in_library, &base);
	foreach (&list : self.by_code) dropped += list.remove_using_test(&handler_in_library, &base);
	return dropped;
}

module magic::events @private;
import std::collections::list, magic;

<* @param [&in] r *>
fn bool handler_in_library(Registration* r, any base) => library::holds_code((void*)r.handler, base);

<* @param [&inout] list *>
fn void remove_registration(List{Registration}* list, void* listener, Handler handler)
{
	foreach (i, r : *list)
	{
		if (r.listener != listener || r.handler != handler) continue;
		list.remove_at(i);
		return;
	}
}
