<*
 Traits: data that a gem adds to an asset. A person writes it in the meta file of the asset, by the name of its type:

     { "id": 300085, "Lod": { "levels": [{ "distance": 20, "triangles": 0.25 }] } }

 An entity has components, and an asset has traits.
*>
module magic::assets;
import std::collections::list, magic;

// --- Types ---

<* How the registry reads a trait from a meta file. Make one with `assets::trait_type`. *>
struct TraitType
{
    String name; // In a meta file, such as `Lod`. Not owned.
    String full_name; // With the module of the type. Not owned.
    sz size;
    assets::ReadTraitFn read;
    assets::FreeTraitFn free;
    void* defaults; // What the trait starts as. Null for a trait that is all zero. Not owned.
}

<*
 @param [&inout] trait
 @return "with what the trait owns from `allocator`, also after a fault"
*>
alias ReadTraitFn @private = fn void?(Allocator allocator, String text, void* trait);

alias FreeTraitFn @private = fn void(Allocator allocator, void* trait);

// --- Public API ---

<*
 Describes the struct `Trait`, for `Registry.register_trait` or `Gem.register_asset_trait`. `assets::try_read_json` says
 how a field gets its value. If the type has a method `fn void? try_check(&self)`, an asset does not get a trait for
 which it gives a fault.

 A handle in a trait is a user of no asset. Call `assets::load` for the trait if it must be one.

 @param [in] defaults : "the value of each field that a file leaves out, with no slice and no text; null for zero"
*>
fn assets::TraitType trait_type(Trait* defaults = null) <Trait>
{
    return {
        .name = Trait::name,
        .full_name = Trait::cname,
        .size = Trait::size,
        .read = &try_fill_trait{Trait},
        .free = &free_trait{Trait},
        .defaults = defaults,
    };
}

<*
 Gives the trait of an asset, also of one that is not loaded. A part has the traits of its file. The log says what is
 wrong with a trait one time. A bake step calls `try_read_trait`.

     lod::Lod*? lod = assets::try_get_trait{lod::Lod}(registry, tree);

 @param [&inout] registry
 @return "not owned, valid until the end of the frame or a load of the asset"
 @return? NOT_FOUND : "the asset has no such trait, or the type is not registered; a wrong trait gives its own fault"
*>
macro Trait*? try_get_trait(assets::Registry* registry, handle) <Trait>
{
    return (Trait*)registry.try_find_trait(handle.id, Trait::cname);
}

<*
 Gives the trait in the meta file that bakes now. `try_get_trait` can still have the one before the last save, and the
 cache would then keep a wrong asset.

     lod::Lod? lod = assets::try_read_trait{lod::Lod}(source);

 @param [&in] source
 @return "with its slices and texts from the temporary allocator"
 @return? NOT_FOUND : "the meta file has no such trait, or its type is not registered; a wrong one gives its own fault"
*>
fn Trait? try_read_trait(assets::Source* source) <Trait>
{
    assets::TraitType* type = source.registry.trait_type_of(Trait::cname);
    if (!type) return NOT_FOUND~;
    void*? trait = type.try_read_from(tmem, source.meta);
    if (catch cause = trait)
    {
        source.registry.log.error("'%s' has a wrong trait '%s': %s.", source.path, type.name, cause);
        return cause~;
    }
    if (!trait) return NOT_FOUND~;
    return *(Trait*)trait;
}

<*
 Lets a meta file name the trait type. A gem calls `Gem.register_asset_trait`.

 @param [&inout] self
 @return "false if a type with the same name in a different module is there"
*>
fn bool Registry.register_trait(&self, assets::TraitType type)
{
    foreach (known : self.trait_types)
    {
        if (known.name != type.name || known.full_name == type.full_name) continue;
        self.log.error("The trait '%s' is not registered: '%s' has its name.", type.full_name, known.full_name);
        return false;
    }
    self.trait_types.push(type);
    return true;
}

<*
 Removes the trait type, and the trait of each asset that has it.

 @param [&inout] self
*>
fn void Registry.unregister_trait(&self, assets::TraitType type)
{
    foreach_r (i, known : self.trait_types)
    {
        if (known.read != type.read || known.defaults != type.defaults) continue;
        // All of them, because the next `try_get_trait` reads the ones of a different type again.
        self.by_id.@each_entry(; entry) { entry.value.free_traits(self.allocator); };
        self.trait_types.remove_at(i);
        return;
    }
}

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::collections::object, magic;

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
 @param [&inout] self
 @param full_name : "of the trait type"
 @return? NOT_FOUND
*>
fn void*? Registry.try_find_trait(&self, ulong id, String full_name)
{
    assets::File* file = self.by_id.get_ref(self.whole_of(id))!;
    if (file.state == MISSING) return NOT_FOUND~;
    for (FileTrait* known = file.traits; known; known = known.next)
    {
        if (known.type.full_name != full_name) continue;
        if (!known.data) return known.cause~;
        return known.data;
    }
    assets::TraitType* type = self.trait_type_of(full_name);
    if (!type) return NOT_FOUND~;
    FileTrait* made = alloc::new(self.allocator, FileTrait, { .next = file.traits, .type = *type });
    file.traits = made;
    made.cause = NOT_FOUND;
    void*? data = self.try_read_trait_of(file, type);
    if (catch cause = data)
    {
        self.log.error("'%s' has a wrong trait '%s': %s.", file.path, type.name, cause);
        made.cause = cause;
    }
    made.data = data ?? null;
    if (!made.data) return made.cause~;
    return made.data;
}

<*
 @param [&in] self
 @return "null for a type that is not registered"
*>
fn assets::TraitType* Registry.trait_type_of(&self, String full_name)
{
    foreach_r (&type : self.trait_types) if (type.full_name == full_name) return type;
    return null;
}

<*
 @param [&inout] self
 @param [&in] file
 @param [&in] type
 @return "from the allocator of the registry; null if the meta file has no such trait"
*>
fn void*? Registry.try_read_trait_of(&self, assets::File* file, assets::TraitType* type) => @pool()
{
    String meta = self.files.try_read_text(tmem, string::tformat("%s%s", file.path, META_EXT))!;
    return type.try_read_from(self.allocator, meta);
}

<*
 @param [&in] self
 @param meta : "the JSON of a meta file"
 @return "from `allocator`; null if `meta` has no such trait"
*>
fn void*? TraitType.try_read_from(&self, Allocator allocator, String meta) => @pool()
{
    foreach (entry : try_split_json(meta)!)
    {
        if (entry.name != self.name) continue;
        void* trait = alloc::calloc(allocator, self.size);
        if (self.defaults) mem::copy(trait, self.defaults, self.size);
        defer catch
        {
            self.free(allocator, trait);
            alloc::free(allocator, trait);
        }
        self.read(allocator, (String)entry.value, trait)!;
        return trait;
    }
    return null;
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
