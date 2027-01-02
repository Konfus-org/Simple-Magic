<* A registry of things that hear of something, such as the listeners of the events and the watches of the files. *>
module magic;
import std::collections::list;

// --- Types ---

<*
 The things that the engine, the gems and the program registered, in that order. A hook can register and unregister
 while the registry runs the hooks: what it removes does not run, and what it adds runs the next time.

     ulong last = self.watches.last_number;
     ulong number;
     while (try watch = self.watches.try_next(number, last))
     {
         number = watch.number;
         watch.hook(watch.listener);
     }

 A `Listening` has a `ulong number`, which the registry sets, and a method `fn bool is_same(&self, Listening* other)`.
*>
struct ListenerRegistry <Listening>
{
    List{Listening} items;
    ulong last_number; // Of the last thing that was registered. The first one has the number 1.
}

// --- Public API ---

<* @param [&inout] self *>
fn void ListenerRegistry.init(&self, Allocator allocator) => self.items.init(allocator, 0);

<* @param [&inout] self *>
fn void ListenerRegistry.free(&self) => self.items.free();

<* @param [&inout] self *>
fn void ListenerRegistry.register(&self, Listening item)
{
    item.number = ++self.last_number;
    self.items.push(item);
}

<*
 Removes the last thing that is the same as `item`, because a gem removes what it registered from the last one on.

 @param [&inout] self
 @return "the thing, so that the caller can free what it owns"
 @return? NOT_FOUND
*>
fn Listening? ListenerRegistry.try_unregister(&self, Listening item)
{
    foreach_r (i, known : self.items)
    {
        if (!known.is_same(&item)) continue;
        self.items.remove_at(i);
        return known;
    }
    return NOT_FOUND~;
}

<*
 Gives the first thing after `number`, up to `last`. By number and not by index, because a hook can remove things.

 @param [&in] self
 @param last : "the `last_number` from before the first hook ran"
 @return? NOT_FOUND
*>
fn Listening? ListenerRegistry.try_next(&self, ulong number, ulong last)
{
    // The numbers go up, so half of the rest goes in each step. A program can have hundreds of listeners.
    sz low;
    sz high = self.items.len();
    while (low < high)
    {
        sz middle = (low + high) / 2;
        if (self.items[middle].number > number)
        {
            high = middle;
        }
        else
        {
            low = middle + 1;
        }
    }
    if (low == self.items.len() || self.items[low].number > last) return NOT_FOUND~;
    return self.items[low];
}
