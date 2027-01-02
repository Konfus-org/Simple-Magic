<*
 Traits: data that a gem adds to an asset. A person writes it in the meta file of the asset, by the name of its type:

     { "id": 300085, "Lod": { "levels": [{ "distance": 20, "triangles": 0.25 }] } }

 An entity has components, and an asset has traits.
*>
module magic::assets;
import std::core::dstring, std::encoding::json, magic;

// --- Types ---

<* How the registry reads a trait from a meta file. Make one with `assets::trait_type`. *>
struct TraitType
{
    magic::TypeId type;
    String name; // With the module of the type. A meta file has the part after the module, such as `Lod`. Not owned.
    sz size;
    assets::ReadTraitFn read;
    assets::WriteTraitFn write;
    assets::FreeTraitFn free;
    void* defaults; // What the trait starts as. Null for a trait that is all zero. Not owned.
}

<*
 @param [&inout] trait
 @return "with what the trait owns from `allocator`, also after a fault"
*>
alias ReadTraitFn @private = fn void?(Allocator allocator, String text, void* trait);

<*
 @param [&in] trait
 @param [&inout] out
 @return? json::INVALID_NUMBER : "a number is infinite, or is no number"
*>
alias WriteTraitFn @private = fn void?(void* trait, DString* out);

alias FreeTraitFn @private = fn void(Allocator allocator, void* trait);

// --- Public API ---

<*
 Describes the struct `Trait`, for `Registry.register_trait` or `Gem.register_asset_trait`. `assets::try_read_json` says
 how a field gets its value. If the type has a method `fn void? try_check(&self)`, an asset does not get a trait for
 which it gives a fault.

 A trait cannot have a field of the type `Json` or a rotation, because the baked meta file gets the trait from the JSON
 writer of C3, which does not know them.

 A handle in a trait is a user of no asset. Call `assets::load` for the trait if it must be one.

 @param [in] defaults : "the value of each field that a file leaves out, with no slice and no text; null for zero"
*>
fn assets::TraitType trait_type(Trait* defaults = null) <Trait>
{
    return {
        .type = magic::type_id(Trait),
        .name = Trait::cname,
        .size = Trait::size,
        .read = &try_fill_trait{Trait},
        .write = &write_trait{Trait},
        .free = &free_trait{Trait},
        .defaults = defaults,
    };
}

<*
 Gives the trait of an asset, also of one that is not loaded. In a baker, it gives what the person wrote, and the
 baker can change it. The log says what is wrong with a trait one time.

     Lod* lod = app.assets.try_get_trait(tree, Lod)!;

 @param [&inout] self
 @return "not owned, valid until the end of the frame or a load of the asset"
 @return? NOT_FOUND : "the asset has no such trait, or the type is not registered; a wrong trait gives its own fault"
*>
macro Registry.try_get_trait(&self, handle, $Type) => ($Type*)self.try_find_trait(handle.id, magic::type_id($Type))!;

<*
 Gives the trait of an asset, and adds one with the defaults if the asset has none. The added one stays until the asset
 loads again, but one that a baker adds is in the baked meta file.

     app.assets.add_trait(tree, Lod).levels = levels;

 @param [&inout] self
 @return "not owned, valid until the end of the frame or a load of the asset; null if the log says that there is none"
*>
macro Registry.add_trait(&self, handle, $Type)
{
    return ($Type*)self.make_trait(handle.id, magic::type_id($Type), $Type::cname);
}

<*
 Lets a meta file name the trait type. A gem calls `Gem.register_asset_trait`.

 @param [&inout] self
 @return "false if a type with the same name in a different module, or with the same type id, is there"
*>
fn bool Registry.register_trait(&self, assets::TraitType type)
{
    assets::TraitType* known = self.trait_types.find_short(magic::short_name(type.name));
    if (known && known.type != type.type)
    {
        self.log.error("The trait '%s' is not registered: '%s' has its name.", type.name, known.name);
        return false;
    }
    if (assets::TraitType* other = self.trait_types.find_clash(&type))
    {
        self.log.error("The trait '%s' is not registered: '%s' has its type id.", type.name, other.name);
        return false;
    }
    self.trait_types.register(type);
    return true;
}

<*
 Removes the trait type, and the trait of each asset that has it.

 @param [&inout] self
*>
fn void Registry.unregister_trait(&self, assets::TraitType type)
{
    // All of them, because the next `try_get_trait` reads the ones of a different type again.
    self.by_id.@each_entry(; entry) { entry.value.free_traits(self.allocator); };
    self.trait_types.unregister(type);
}

// --- Private API ---

module magic::assets @private;
import std::collections::object, std::core::dstring, std::encoding::json, magic;

// --- Types ---

<* One trait that the registry looked for in the meta file of an asset. *>
struct FileTrait
{
    FileTrait* next; // Of the same file. Owned.
    assets::TraitType type;
    void* data; // Null if the meta file has no such trait, or a wrong one. Owned.
    fault cause; // What is wrong with it. `NOT_FOUND` if the meta file has none.
}

<*
 @param [&in] self
 @param [&in] other
*>
fn bool TraitType.is_same(&self, assets::TraitType* other) => self.read == other.read;

<*
 @param [&inout] self
 @return? NOT_FOUND
*>
fn void*? Registry.try_find_trait(&self, ulong id, magic::TypeId type)
{
    FileTrait* trait = self.try_look_up_trait(id, type)!;
    if (!trait.data) return trait.cause~;
    return trait.data;
}

<*
 @param [&inout] self
 @param name : "of the type with its module, for the log"
 @return "null if there is no such asset or trait type"
*>
fn void* Registry.make_trait(&self, ulong id, magic::TypeId type, String name)
{
    FileTrait*? trait = self.try_look_up_trait(id, type);
    if (catch trait)
    {
        self.log.error("Asset %d gets no trait '%s': there is no such asset or no such trait.", id, name);
        return null;
    }
    if (!trait.data) trait.data = trait.type.make(self.allocator);
    return trait.data;
}

<*
 Gives the entry of a trait, and reads the meta file at the first look.

 @param [&inout] self
 @return? NOT_FOUND : "there is no such asset or trait type"
*>
fn FileTrait*? Registry.try_look_up_trait(&self, ulong id, magic::TypeId type) => @pool()
{
    assets::File* file = self.by_id.get_ref(id)!;
    if (file.state == MISSING) return NOT_FOUND~;
    for (FileTrait* known = file.traits; known; known = known.next) if (known.type.type == type) return known;
    assets::TraitType* trait_type = self.trait_types.find(type);
    if (!trait_type) return NOT_FOUND~;

    String path = file.path;
    // The baked one has what the bakers wrote. The log has each mistake of the bake.
    if (file.state != BAKING) path = bake(self, path) ?? path;
    FileTrait* made = alloc::new(
        self.allocator,
        FileTrait,
        { .next = file.traits, .type = *trait_type, .cause = NOT_FOUND }
    );
    file.traits = made;
    void*? data = self.try_read_trait(path, trait_type);
    if (catch cause = data)
    {
        self.log.error("'%s' has a wrong trait '%s': %s.", file.path, magic::short_name(trait_type.name), cause);
        made.cause = cause;
    }
    made.data = data ?? null;
    return made;
}

<*
 @param [&inout] self
 @param path : "of the asset file"
 @param [&in] type
 @return "from the allocator of the registry; null if the meta file has no such trait"
*>
fn void*? Registry.try_read_trait(&self, String path, assets::TraitType* type)
{
    String meta = self.files.try_read_text(tmem, string::tformat("%s%s", path, META_EXT))!;
    foreach (entry : try_split_json(meta)!)
    {
        if (entry.name != magic::short_name(type.name)) continue;
        void* trait = type.make(self.allocator);
        defer catch
        {
            type.free(self.allocator, trait);
            alloc::free(self.allocator, trait);
        }
        type.read(self.allocator, (String)entry.value, trait)!;
        return trait;
    }
    return null;
}

<*
 @param [&in] self
 @return "a trait with the defaults, from `allocator`"
*>
fn void* TraitType.make(&self, Allocator allocator)
{
    void* trait = alloc::calloc(allocator, self.size);
    if (self.defaults) mem::copy(trait, self.defaults, self.size);
    return trait;
}

<* @param [&inout] self *>
fn void File.free_traits(&self, Allocator allocator)
{
    while (self.traits)
    {
        FileTrait* trait = self.traits;
        self.traits = trait.next;
        if (trait.data) trait.type.free(allocator, trait.data);
        alloc::free(allocator, trait.data);
        alloc::free(allocator, trait);
    }
}

<* @param [&inout] data *>
fn void? try_fill_trait(Allocator allocator, String text, void* data) <Trait>
{
    Trait* trait = data;
    try_read_json{Trait}(allocator, text, trait)!;
    $if $defined((*trait).try_check()): trait.try_check()!; $endif
}

<* @param [&inout] data *>
fn void free_trait(Allocator allocator, void* data) <Trait>
{
    object::recursively_free{Trait}(allocator, (Trait*)data);
}

<*
 @param [&in] data
 @param [&inout] out
*>
fn void? write_trait(void* data, DString* out) <Trait> => json::marshal_to(out, *(Trait*)data);
