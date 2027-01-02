<*
 The parts of an asset: more assets of its type in the same file, such as the simpler versions of a model. A bake step
 adds them. Each one loads, unloads and has users of its own.
*>
module magic::assets;
import magic;

// --- Public API ---

<*
 Gives the handle of a part. The asset has its parts in the order in which the bake steps gave them.

     assets::Handle{assets::Model} simple = assets::part(registry, tree, 1);

 @param [&inout] registry
 @param handle : "of the asset or of a part of it"
 @param number : "from 1; 0 for the asset itself"
 @return "a handle with the id 0 if there is no such asset; a part that is not there does not load"
*>
macro part(assets::Registry* registry, handle, uint number)
{
    return ($Typeof(handle)){ registry.part_of(handle.id, number) };
}

<*
 Gives the handle of the asset that `handle` is a part of, or `handle` itself.

 @param [&in] registry
*>
macro whole(assets::Registry* registry, handle) => ($Typeof(handle)){ registry.whole_of(handle.id) };

// --- Private API ---

module magic::assets @private;
import std::collections::list, std::hash::fnv64a, magic;

<* The bit in the id of each part, so that it is not in the range of the ids that a person counts up. *>
const ulong PART_BIT = 1UL << 62;

<*
 Gives the id of a part, and makes its entry at the first call.

 @param [&inout] self
*>
fn ulong Registry.part_of(&self, ulong id, uint number)
{
    id = self.whole_of(id);
    assets::File*? whole = self.by_id.get_ref(id);
    if (catch whole) return 0;
    if (!number) return id;

    ulong[2] key = { id, number };
    ulong found = (fnv64a::hash(((char*)&key)[:ulong[2]::size]) & (PART_BIT - 1)) | PART_BIT;
    if (self.by_id.has_key(found)) return found;
    self.by_id.set(found, { .state = MISSING, .whole = id, .part = number });
    assets::File*? part = self.by_id.get_ref(found);
    if (try part && whole.state != MISSING) self.find_part(part, whole);
    return found;
}

<* @param [&in] self *>
fn ulong Registry.whole_of(&self, ulong id)
{
    assets::File*? file = self.by_id.get_ref(id);
    if (catch file) return id;
    return file.part ? file.whole : id;
}

<*
 Gives the entry of each part that somebody asked for.

 @param [&in] self
 @return "from the temporary allocator"
*>
fn List{assets::File*} Registry.parts_of(&self, ulong id)
{
    List{assets::File*} parts;
    parts.tinit();
    self.by_id.@each_entry(; entry)
    {
        if (entry.value.part && entry.value.whole == id) parts.push(&entry.value);
    };
    return parts;
}

<*
 Gives a part the file of its asset.

 @param [&inout] self
 @param [&inout] part : "MISSING"
 @param [&in] whole
*>
fn void Registry.find_part(&self, assets::File* part, assets::File* whole)
{
    part.path = whole.path.copy(self.allocator);
    part.state = UNLOADED;
    self.set_type(part, whole.meta_type);
}
