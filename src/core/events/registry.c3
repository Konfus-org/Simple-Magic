<* The listeners of each event, and the queue of events for the end of the frame. *>
module magic::events;
import std::collections::list, magic;

// --- Types ---

<* The listeners, and the events that wait for the end of the frame. *>
struct Registry
{
    Allocator allocator;
    List{events::Registration} listeners;
    List{events::QueuedEvent} pending;
    ulong last_number; // The number of the last registration.
}

<* One listener of one type of event. `events::registration` makes it. *>
struct Registration
{
    String type; // The name of the event type, with its module. Not owned.
    void* listener; // Not owned.
    events::ListenerHook{void, void} hook;
    ulong number; // From 1, in the order of registration. The registry sets it.
}

struct QueuedEvent @private
{
    void* sender; // Not owned.
    events::Event event; // The data and after it the name, because a gem can unload before it fires. Owned.
}

// --- Public API ---

<* @param [&inout] self *>
fn void Registry.init(&self, Allocator allocator)
{
    self.allocator = allocator;
    self.listeners.init(allocator, 0);
    self.pending.init(allocator, 0);
}

<* @param [&inout] self *>
fn void Registry.free(&self)
{
    foreach (queued : self.pending) self.free_event(queued.event);
    self.listeners.free();
    self.pending.free();
}

<*
 Registers `hook` for the events of the type that it takes, or for each event if it takes an `events::Event`.
 The hooks for each event run before the hooks of one type, and then in the order of registration. A hook can register
 and unregister hooks, and a new one does not get the event that fires now.

     fn bool Hud.on_resize(&self, void* sender, events::WindowResize* evt) { ... }

     app.events.register(&hud, &Hud.on_resize);

 @param [&inout] self
 @param listener : "given to the hook with each event; must stay in memory until `unregister`"
 @param hook : "an `events::ListenerHook` for the type of `listener`"
*>
macro void Registry.register(&self, listener, hook) => self.add_listener(events::registration(listener, hook));

<*
 Removes one registration. Give it the same arguments as `register`.

 @param [&inout] self
*>
macro void Registry.unregister(&self, listener, hook) => self.remove_listener(events::registration(listener, hook));

<*
 Gives `evt` now to the hooks of each event, then to the hooks of its type, until one handles it.

     app.events.fire(self, (events::WindowResize){ { 640, 480 } });

 @param [&in] self
 @param sender : "a pointer, or null"
 @return "true if a hook handled the event"
*>
macro bool Registry.fire(&self, sender, evt)
{
    $assert $Typeof(evt)::kind != POINTER && $Typeof(evt) != events::Event : "Fire the event itself.";
    $Typeof(evt) data = evt;
    events::Event event = { $Typeof(evt)::cname, &data };
    return self.fire_event(sender, &event);
}

<*
 Puts a copy of `evt` in the queue, which fires in order at the end of the frame. What `evt` points at must stay in
 memory until then.

 @param [&inout] self
 @param sender : "a pointer that must stay in memory until the event fires, or null"
*>
macro void Registry.queue(&self, sender, evt)
{
    $assert $Typeof(evt)::kind != POINTER && $Typeof(evt) != events::Event : "Queue the event itself.";
    $assert $Typeof(evt)::alignment <= MAX_ALIGNMENT : "The alignment of an event must be 16 or less.";
    $Typeof(evt) data = evt;
    self.queue_event(sender, { $Typeof(evt)::cname, &data }, $Typeof(evt)::size);
}

<*
 Fires each event of the queue in order, with the events that a hook adds during the call.

 @param [&inout] self
*>
fn void Registry.process_queue(&self)
{
    while (try queued = self.pending.pop_first())
    {
        self.fire_event(queued.sender, &queued.event);
        self.free_event(queued.event);
    }
}

<* Gives the registration of a hook, after the compiler made sure that it takes `listener`. *>
macro events::Registration registration(listener, hook)
{
    var $Evt = $Typefrom($Typeof(hook)::params[2].type.inner);
    events::ListenerHook{$Typeof(*listener), $Evt} typed = hook;
    return { .type = $Evt::cname, .listener = listener, .hook = (events::ListenerHook{void, void})typed };
}

<*
 Does the work of `register`.

 @param [&inout] self
*>
fn void Registry.add_listener(&self, events::Registration registration)
{
    registration.number = ++self.last_number;
    self.listeners.push(registration);
}

<*
 Does the work of `unregister`.

 @param [&inout] self
*>
fn void Registry.remove_listener(&self, events::Registration registration)
{
    foreach (i, r : self.listeners)
    {
        if (r.type != registration.type) continue;
        if (r.listener != registration.listener || r.hook != registration.hook) continue;
        self.listeners.remove_at(i);
        return;
    }
}

// --- Private API ---

module magic::events @private;
import std::collections::list, magic;

<* The largest alignment of an event, which each block of the heap has. *>
const usz MAX_ALIGNMENT = 16;

<*
 @param [&in] self
 @param [in] sender
 @param [&in] event
 @return "true if a hook handled the event"
*>
fn bool Registry.fire_event(&self, void* sender, events::Event* event)
{
    ulong last = self.last_number;
    return self.call_hooks(events::Event::cname, sender, event, last)
        || self.call_hooks(event.type, sender, event.data, last);
}

<*
 @param [&in] self
 @param type : "of the hooks to call"
 @param [in] sender
 @param [&in] evt
 @param last : "the number of the last registration that gets the event"
 @return "true if a hook handled the event"
*>
fn bool Registry.call_hooks(&self, String type, void* sender, void* evt, ulong last)
{
    ulong number;
    while (try next = self.next_listener(type, number))
    {
        if (next.number > last) return false;
        number = next.number;
        if (next.hook(next.listener, sender, evt)) return true;
    }
    return false;
}

<*
 Gives the first listener of `type` after `number`. By number and not by index, because a hook can remove listeners.

 @param [&in] self
 @return? NOT_FOUND
*>
fn events::Registration? Registry.next_listener(&self, String type, ulong number)
{
    foreach (r : self.listeners) if (r.number > number && r.type == type) return r;
    return NOT_FOUND~;
}

<*
 @param [&inout] self
 @param [in] sender
 @param size : "of the data of the event, in bytes"
*>
fn void Registry.queue_event(&self, void* sender, events::Event event, sz size)
{
    char* data = alloc::malloc(self.allocator, size + event.type.len);
    mem::copy(data, event.data, size);
    mem::copy(data + size, event.type.ptr, event.type.len);
    self.pending.push({ sender, { (String)data[size:event.type.len], data } });
}

<* @param [&in] self *>
fn void Registry.free_event(&self, events::Event event) => alloc::free(self.allocator, event.data);
