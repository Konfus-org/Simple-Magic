<* The listeners of each event, and the queue of events for the end of the frame. *>
module magic::events;
import std::collections::list, magic;

// --- Types ---

<* The listeners of each event code, and the events that wait for the end of the frame. *>
struct Registry
{
    List{events::Registration}[events::Code::len] by_code;
    List{events::Registration} catch_all;
    List{events::Queued} pending;
}

struct Registration @private
{
    void* listener;
    events::AnyHook hook;
}

struct Queued @private
{
    void* sender;
    events::Event event;
}

// --- Public API ---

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

     fn bool Hud.on_resize(&self, void* sender, events::Event* evt) { ... }

     app.events.listen(&hud, &Hud.on_resize, WINDOW_RESIZED);

 @param [&inout] self
 @param listener : "given to the hook with each event; must stay in memory until `stop_listening`"
 @param hook : "an `events::Hook` for the type of `listener`"
*>
macro void Registry.listen(&self, listener, hook, events::Code code = ...)
{
    events::AnyHook any_hook = events::any_hook(listener, hook);
    $if $defined(code):
        self.by_code[code.ordinal].push({ listener, any_hook });
    $else
        self.catch_all.push({ listener, any_hook });
    $endif
}

<*
 Removes one registration. Give it the same arguments as `listen`.

 @param [&inout] self
*>
macro void Registry.stop_listening(&self, listener, hook, events::Code code = ...)
{
    events::AnyHook any_hook = events::any_hook(listener, hook);
    $if $defined(code):
        self.remove(listener, any_hook, hears_each_event: false, code: code);
    $else
        self.remove(listener, any_hook, hears_each_event: true);
    $endif
}

<*
 Does the work of `stop_listening` for a list of listeners of more than one type.

 @param [&inout] self
 @param [in] listener
 @param code : "has no meaning for a hook that hears each event"
*>
fn void Registry.remove(
    &self,
    void* listener,
    events::AnyHook hook,
    bool hears_each_event,
    events::Code code = {})
{
    List{events::Registration}* list = hears_each_event ? &self.catch_all : &self.by_code[code.ordinal];
    foreach (i, r : *list)
    {
        if (r.listener != listener || r.hook != hook) continue;
        list.remove_at(i);
        return;
    }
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
