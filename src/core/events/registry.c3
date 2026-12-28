<* The listeners of each event, and the queue of events for the end of the frame. *>
module magic::events;
import std::collections::list, magic;

struct Registration @private
{
    void* listener;
    events::Hook hook;
}

struct Queued @private
{
    void* sender;
    events::Event event;
}

<* The listeners of each event code, and the events that wait for the end of the frame. *>
struct Registry
{
    List{events::Registration}[events::Code::len] by_code;
    List{events::Registration} catch_all;
    List{events::Queued} pending;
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
 Registers `hook` for the events of `code`, or for each event if there is no `code`.
 The hooks for each event run before the hooks of one code, and then in the order of registration.

 @param [&inout] self
 @param [in] listener : "given to the hook with each event"
 @require hook != null
*>
macro void Registry.listen(&self, void* listener, events::Hook hook, events::Code code = ...)
{
    $if $defined(code):
        self.by_code[code.ordinal].push({ listener, hook });
    $else
        self.catch_all.push({ listener, hook });
    $endif
}

<*
 Removes one registration. Give it the same arguments as `listen`.

 @param [&inout] self
 @param [in] listener
*>
macro void Registry.stop_listening(&self, void* listener, events::Hook hook, events::Code code = ...)
{
    $if $defined(code):
        remove_registration(&self.by_code[code.ordinal], listener, hook);
    $else
        remove_registration(&self.catch_all, listener, hook);
    $endif
}

<*
 Gives `evt` now to the hooks of each event, then to the hooks of its code, until one handles it.

 @param [&in] self
 @param [in] sender
 @return "true if a hook handled the event"
*>
fn bool Registry.fire(&self, void* sender, events::Event evt)
{
    foreach (r : self.catch_all)
    {
        if (r.hook(r.listener, sender, &evt)) return true;
    }
    foreach (r : self.by_code[evt.code.ordinal])
    {
        if (r.hook(r.listener, sender, &evt)) return true;
    }
    return false;
}

<*
 Puts `evt` in the queue, which fires in order at the end of the frame.

 @param [&inout] self
 @param [in] sender
*>
fn void Registry.queue(&self, void* sender, events::Event evt) => self.pending.push({ sender, evt });

<*
 Fires each event of the queue in order, with the events that a hook adds during the call.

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
 Removes each registration whose hook is in `library`.

 @param [&inout] self
 @param [&inout] libraries
 @param [in] library : "a result of `Libraries.library_of`"
 @return "the number of registrations that it removed"
*>
fn sz Registry.forget_library(&self, platform::Libraries* libraries, void* library)
{
    sz dropped = forget(&self.catch_all, libraries, library);
    foreach (&list : self.by_code) dropped += forget(list, libraries, library);
    return dropped;
}

module magic::events @private;
import std::collections::list, magic;

<*
 @param [&inout] list
 @param [&inout] libraries
 @param [in] library
*>
fn sz forget(List{events::Registration}* list, platform::Libraries* libraries, void* library)
{
    sz dropped = 0;
    foreach_r (i, r : *list)
    {
        if (!libraries.has_address(library, (void*)r.hook)) continue;
        list.remove_at(i);
        dropped++;
    }
    return dropped;
}

<*
 @param [&inout] list
 @param [in] listener
*>
fn void remove_registration(List{events::Registration}* list, void* listener, events::Hook hook)
{
    foreach (i, r : *list)
    {
        if (r.listener != listener || r.hook != hook) continue;
        list.remove_at(i);
        return;
    }
}
