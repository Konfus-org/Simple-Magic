<* A registry of things that belong to a type, such as the serializers of the assets. *>
module magic;
import std::collections::list;

// --- Types ---

<*
 The things that the engine, the gems and the program registered, in that order. Two can have the same type, and the
 last one wins. So a gem can replace a thing of the engine, which is there again after the gem unloads.

 An `Item` has a `TypeId type` and a method `fn bool is_same(&self, Item* other)`, because C3 cannot compare functions
 in a struct with `==`. It also has a `String name` if a file can name the type. The name is `Type::name`, such as
 `Model` or `Crate{Mark}`. Two types of different modules can share it, so code compares types and not names.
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
 Gives the last thing of a type, or null.

     self.trait_types.find(type_id(Lod)); // In code.
     self.trait_types.find("Lod"); // For a name from a file. The items must have a `name`.

 @param [&in] self
 @param key : "the `TypeId` or the name of the type"
 @return "not owned, valid until the next `register` or `unregister`"
*>
macro Item* TypeRegistry.find(&self, key)
{
    foreach_r (&item : self.items)
    {
        $switch $Typeof(key):
            $case TypeId:
                if (item.type == key) return item;
            $case String:
                if (item.name == key) return item;
            $default:
                $error "A registry finds a thing by the id or the name of its type.";
        $endswitch
    }
    return null;
}

<*
 Says if a different type has the type id of `item`. The names of two types can give one id, but the chance is very
 small. The items must have a `name`.

 @param [&in] self
 @param [&in] item
*>
macro bool TypeRegistry.has_clash(&self, Item* item)
{
    Item* known = self.find(item.type);
    return known && known.name != item.name;
}
