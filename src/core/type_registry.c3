<* A registry of things that belong to a type, such as the serializers of the assets. *>
module magic;
import std::collections::list;

// --- Types ---

<*
 The things that the engine, the gems and the program registered, in that order. Two can have the same type, and the
 last one wins. So a gem can replace a thing of the engine, which is there again after the gem unloads.

 An `Item` has a `TypeId type`, a `String name` and a method `fn bool is_same(&self, Item* other)`, because C3 cannot
 compare functions in a struct with `==`. The name is `Type::name`, such as `Model` or `Crate{Mark}`, which a file that
 a person writes can have. Two types of different modules can share it, so code compares types and not names.
*>
struct TypeRegistry <Item>
{
    List{Item} items;
}

// --- Public API ---

<* @param [&inout] self *>
fn void TypeRegistry.init(&self, Allocator allocator) => self.items.init(allocator, 0);

<* @param [&inout] self *>
fn void TypeRegistry.free(&self) => self.items.free();

<* @param [&inout] self *>
fn void TypeRegistry.register(&self, Item item) => self.items.push(item);

<*
 Removes the last thing that is the same as `item`. Does nothing if there is none.

 @param [&inout] self
*>
fn void TypeRegistry.unregister(&self, Item item)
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
fn Item* TypeRegistry.find(&self, TypeId type)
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
fn Item* TypeRegistry.find_clash(&self, Item* item)
{
    Item* known = self.find(item.type);
    return known && known.name != item.name ? known : null;
}

<*
 Gives the last thing with the name, or null. Only for a name from a file: code knows the type.

 @param [&in] self
 @return "not owned, valid until the next `register` or `unregister`"
*>
fn Item* TypeRegistry.find_named(&self, String name)
{
    foreach_r (&item : self.items) if (item.name == name) return item;
    return null;
}
