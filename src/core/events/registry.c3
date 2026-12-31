<* The listeners of each event, and the queue of events for the end of the frame. *>
module magic::events;
import std::collections::list, magic;

// --- Types ---

<* The listeners, and the events that wait for the end of the frame. *>
struct Registry
{
    Allocator allocator;
    List{events::Registration} listeners;
    List{events::Queued} pending;
}

<* One listener of one type of event. `events::registration` makes it. *>
struct Registration
{
    String type; // The name of the event type, with its module. Not owned.
    void* listener; // Not owned.
    events::Hook hook;
}

struct Queued @private
{
    void* sender; // Not owned.
    events::Event event; // A copy of the name and the data, because a gem can unload before the event fires. Owned.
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
 The hooks for each event run before the hooks of one type, and then in the order of registration.

     fn bool Hud.on_resize(&self, void* sender, events::WindowResize* evt) { ... }

     app.events.register(&hud, &Hud.on_resize);

 @param [&inout] self
 @param listener : "given to the hook with each event; must stay in memory until `unregister`"
 @param hook : "an `events::ListenerHook` for the type of `listener`"
*>
macro void Registry.register(&self, listener, hook) => self.add(events::registration(listener, hook));

<*
 Removes one registration. Give it the same arguments as `register`.

 @param [&inout] self
*>
macro void Registry.unregister(&self, listener, hook) => self.remove(events::registration(listener, hook));

<*
 Gives `evt` now to the hooks of each event, then to the hooks of its type, until one handles it.

     app.events.fire(self, (events::WindowResize){ { 640, 480 } });

 @param [&in] self
 @param sender : "a pointer, or null"
 @return "true if a hook handled the event"
*>
macro bool Registry.fire(&self, sender, evt)
{
    $assert $Typeof(evt) != events::Event : "Fire the event itself, and not an `Event` of it.";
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
    $assert $Typeof(evt) != events::Event : "Queue the event itself, and not an `Event` of it.";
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
    return { $Evt::cname, listener, (events::Hook)typed };
}

<*
 Does the work of `register`.

 @param [&inout] self
*>
fn void Registry.add(&self, events::Registration registration) => self.listeners.push(registration);

<*
 Does the work of `unregister`.

 @param [&inout] self
*>
fn void Registry.remove(&self, events::Registration registration)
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
    foreach (r : self.listeners)
    {
        if (r.type == events::Event::cname && r.hook(r.listener, sender, event)) return true;
    }
    foreach (r : self.listeners)
    {
        if (r.type == event.type && r.hook(r.listener, sender, event.data)) return true;
    }
    return false;
}

<*
 @param [&inout] self
 @param [in] sender
 @param size : "of the data of the event, in bytes"
*>
fn void Registry.queue_event(&self, void* sender, events::Event event, sz size)
{
    void* data = alloc::malloc(self.allocator, size);
    mem::copy(data, event.data, size);
    self.pending.push({ sender, { event.type.copy(self.allocator), data } });
}

<* @param [&in] self *>
fn void Registry.free_event(&self, events::Event event)
{
    event.type.free(self.allocator);
    alloc::free(self.allocator, event.data);
}
