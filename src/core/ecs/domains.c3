<* The domains of the world: the entities that come from files, which load and unload as one. *>
module magic::ecs;
import std::collections::list, magic;

// --- Constants and faults ---

<* Nearer than this, in metres, two places are the same one. A place that is a sum of others is not exact. *>
const float SAME_PLACE = 0.01;

// --- Types ---

<* One load of a domain. No other load of the app gets the same one. The id 0 names no load. *>
typedef LoadedDomain @constinit = inline ulong;

<* What the world made from one load of a domain. *>
struct DomainEntities @private
{
    ecs::LoadedDomain id;
    assets::Handle{assets::Domain} asset; // The world is its user.
    maths::Vector3 position; // Where the positions of the file start.
    ecs::Entity[] entities; // Owned.
    List{ulong} assets; // The ids of the assets that the components use, one for each user. Owned.
}

// --- Public API ---

<*
 Makes the entities of a domain. The world can have many domains at the same time, and one domain more than one time:

     ecs::LoadedDomain town = app.world.try_load(TOWN)!;
     ecs::LoadedDomain north = app.world.try_load(HOUSE, { 0, 0, 40 })!;
     ecs::LoadedDomain south = app.world.try_load(HOUSE, { 0, 0, -40 })!;
     app.world.unload(north);

 An asset that loads again does not change the entities that are there.

 @param [&inout] self
 @param position : "is added to the position of each `Transform` of the file"
 @return? assets::NOT_LOADED
*>
fn ecs::LoadedDomain? World.try_load(
    &self,
    assets::Handle{assets::Domain} domain,
    maths::Vector3 position = {}
) => @pool()
{
    assets::Domain* asset = assets::try_load(self.assets, domain)!;
    Allocator allocator = self.domains.allocator;
    ecs::DomainEntities made = {
        .id = (ecs::LoadedDomain)++self.loads,
        .asset = domain,
        .position = position,
        .entities = alloc::new_array(allocator, ecs::Entity, asset.entities.len),
    };
    made.assets.init(allocator, 0);
    foreach (i, text : asset.entities) made.entities[i] = self.create_from(text, &made);
    self.domains.push(made);
    self.log.trace("Loaded the domain %d.", domain.id);
    return made.id;
}

<*
 Deletes the entities of the domain, also the ones that changed, and stops the use of their assets. Does nothing if the
 domain is not loaded.

 @param [&inout] self
*>
fn void World.unload(&self, ecs::LoadedDomain domain)
{
    foreach (i, loaded : self.domains)
    {
        if (loaded.id != domain) continue;
        self.domains.remove_at(i);
        foreach (entity : loaded.entities) self.delete(entity);
        assets::unload_ids(self.assets, loaded.assets.array_view());
        loaded.assets.free();
        alloc::free(self.domains.allocator, loaded.entities);
        assets::unload(self.assets, loaded.asset);
        self.log.trace("Unloaded the domain %d.", loaded.asset.id);
        return;
    }
}

<*
 Unloads each domain. The entities that the game made stay.

 @param [&inout] self
*>
fn void World.unload_all(&self)
{
    while (self.domains.len()) self.unload(self.domains[^1].id);
}

<* @param [&in] self *>
fn bool World.is_loaded(&self, ecs::LoadedDomain domain)
{
    foreach (loaded : self.domains) if (loaded.id == domain) return true;
    return false;
}

<*
 Says if the domain is loaded with its start at `position`, or nearer to it than `SAME_PLACE`.

 @param [&in] self
*>
fn bool World.is_loaded_at(&self, assets::Handle{assets::Domain} domain, maths::Vector3 position)
{
    foreach (loaded : self.domains)
    {
        if (loaded.asset.id == domain.id && (loaded.position - position).length() < SAME_PLACE) return true;
    }
    return false;
}
