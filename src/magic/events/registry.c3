<* Who listens to what, and the events queued for the end of the frame. *>
module magic::events;
import std::collections::list, magic;

struct Registration @private
{
    void* listener;
    Handler handler;
}

struct Queued @private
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
fn void Registry.init(&self, Allocator allocator)
{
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
 Drop every listener whose handler lies in `library`, as `platform` tells it.

 @param [&inout] self
 @param [&inout] platform
 @return "how many were dropped"
*>
fn sz Registry.forget_library(&self, Platform* platform, void* library)
{
    sz dropped = forget(&self.catch_all, platform, library);
    foreach (&list : self.by_code) dropped += forget(list, platform, library);
    return dropped;
}

module magic::events @private;
import std::collections::list, magic;

<*
 @param [&inout] list
 @param [&inout] platform
*>
fn sz forget(List{Registration}* list, Platform* platform, void* library)
{
    sz dropped = 0;
    foreach_r (i, r : *list)
    {
        if (!platform.library_holds(library, (void*)r.handler)) continue;
        list.remove_at(i);
        dropped++;
    }
    return dropped;
}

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
