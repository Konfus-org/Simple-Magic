<* A registry of things that belong to a type, such as the serializers of the assets. *>
module magic::utils;
import std::collections::list;

// --- Types ---

<*
 The things that the engine, the gems and the program registered, in that order. Two can have the same type, and the
 last one wins. So a gem can replace a thing of the engine, which is there again after the gem unloads.

 An `Item` has a `utils::TypeId type`, a `String name`, which is the name of the type with its module, and a method
 `fn bool is_same(&self, Item* other)`, because C3 cannot compare functions in a struct with `==`.
*>
struct NameRegistry <Item>
{
    List{Item} items;
}

// --- Public API ---

<* @param [&inout] self *>
fn void NameRegistry.init(&self, Allocator allocator) => self.items.init(allocator, 0);

<* @param [&inout] self *>
fn void NameRegistry.free(&self) => self.items.free();

<* @param [&inout] self *>
fn void NameRegistry.register(&self, Item item) => self.items.push(item);

<*
 Removes the last thing that is the same as `item`. Does nothing if there is none.

 @param [&inout] self
*>
fn void NameRegistry.unregister(&self, Item item)
{
    foreach_r (i, &known : self.items)
    {
        if (!known.is_same(&item)) continue;
        self.items.remove_at(i);
        return;
    }
}

<*
 Gives the last thing of the type, or null.

 @param [&in] self
 @return "not owned, valid until the next `register` or `unregister`"
*>
fn Item* NameRegistry.find(&self, utils::TypeId type)
{
    foreach_r (&item : self.items) if (item.type == type) return item;
    return null;
}

<*
 Gives a thing with the same type id as `item` and a different name, or null. The names of two types can give one id,
 but the chance is very small.

 @param [&in] self
 @param [&in] item
*>
fn Item* NameRegistry.find_clash(&self, Item* item)
{
    Item* known = self.find(item.type);
    return known && known.name != item.name ? known : null;
}

<*
 Gives the last thing whose name has `name` after its module, or null. A file that a person writes has such a name.

 @param [&in] self
 @return "not owned, valid until the next `register` or `unregister`"
*>
fn Item* NameRegistry.find_short(&self, String name)
{
    foreach_r (&item : self.items) if (short_name(item.name) == name) return item;
    return null;
}

<*
 Gives the name of a type without its module, such as `Model` for `magic.assets.Model`.

 @return "a part of `name`"
*>
fn String short_name(String name) => name[(name.rindex_of_char('.') ?? -1) + 1..];
