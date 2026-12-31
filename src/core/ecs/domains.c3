<* The domains of the world: the entities that come from files, which load and unload as one. *>
module magic::ecs;
import std::collections::list, magic;

// --- Constants and faults ---

<* Nearer than this, in metres, two places are the same one. A place that is a sum of others is not exact. *>
const float SAME_PLACE_DISTANCE = 0.01;

// --- Types ---

<* One load of a domain. No other load of the app gets the same one. The id 0 names no load. *>
typedef LoadedDomain @constinit = inline ulong;

<* A place where a domain is loaded, but whose asset is not there. *>
struct MissingDomain
{
    assets::Handle{assets::Domain} asset;
    maths::Vector3 position; // Where the domain must start.
}

<* What the world made from one load of a domain. *>
struct DomainEntities @private
{
    ecs::LoadedDomain id;
    assets::Handle{assets::Domain} asset; // The world is its user.
    maths::Vector3 position; // Where the positions of the file start.
    ecs::Entity[] entities; // Owned.
    ulong version; // Of the asset.
    bool is_unknown; // No asset had the id at the last load of `asset`.
    List{ulong} assets; // The ids of the assets that the components use, one for each user. Owned.
}

// --- Public API ---

<*
 Makes the entities of a domain. The world can have many domains at the same time, and one domain more than one time:

     ecs::LoadedDomain town = app.world.try_load(TOWN)!;
     ecs::LoadedDomain north = app.world.try_load(HOUSE, { 0, 0, 40 })!;
     ecs::LoadedDomain south = app.world.try_load(HOUSE, { 0, 0, -40 })!;
     app.world.unload(north);

 If the asset loads again, `reload` makes the entities again. A domain whose file does not load, or that has an id that
 no asset has, is loaded with no entities, and the renderer shows a cube at its place. The log says why.

 @param [&inout] self
 @param position : "is added to the position of each `Transform` of the file"
 @return? assets::NOT_LOADED : "the handle is empty"
*>
fn ecs::LoadedDomain? World.try_load(
    &self,
    assets::Handle{assets::Domain} domain,
    maths::Vector3 position = {}
) => @pool()
{
    if (!domain.id) return assets::NOT_LOADED~;
    ecs::DomainEntities made = {
        .id = (ecs::LoadedDomain)++self.last_domain,
        .asset = domain,
        .position = position,
    };
    // It stays also if it failed, so that its entities come when a person makes the file right.
    self.load_asset(&made);
    assets::Domain empty;
    self.make_entities(&made, assets::try_get(self.assets, made.asset) ?? &empty);
    self.domains.push(made);
    self.log.trace("Loaded the domain %d.", domain.asset_id());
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
        self.free_entities(&loaded);
        assets::unload(self.assets, loaded.asset);
        self.log.trace("Unloaded the domain %d.", loaded.asset.asset_id());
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

<*
 Makes the entities of each domain again whose asset loaded again. The domain keeps its id and its place, and a change
 that the game made to its entities is lost. A domain whose file is gone has no entities until the file is there again.
 The app calls it at the end of each frame.

 @param [&inout] self
*>
fn void World.reload(&self)
{
    foreach (&loaded : self.domains)
    {
        // Only one time, because the log gets a line for each load that fails.
        if (loaded.is_unknown && self.assets.has_file(loaded.asset.asset_id())) self.load_asset(loaded);
        ulong version = assets::try_version(self.assets, loaded.asset) ?? 0;
        if (version == loaded.version) continue;
        ecs::DomainEntities old = *loaded;
        assets::Domain empty;
        self.make_entities(loaded, assets::try_get(self.assets, loaded.asset) ?? &empty);
        // After the new ones, so that an asset that both use stays loaded.
        self.free_entities(&old);
        self.log.info("The domain %d has %d entities now.", loaded.asset.id, loaded.entities.len);
    }
}

<* @param [&in] self *>
fn bool World.is_loaded(&self, ecs::LoadedDomain domain)
{
    foreach (loaded : self.domains) if (loaded.id == domain) return true;
    return false;
}

<*
 Says if the domain is loaded with its start at `position`, or nearer to it than `SAME_PLACE_DISTANCE`.

 @param [&in] self
*>
fn bool World.is_loaded_at(&self, assets::Handle{assets::Domain} domain, maths::Vector3 position)
{
    foreach (loaded : self.domains)
    {
        if (loaded.asset.asset_id() != domain.asset_id()) continue;
        if ((loaded.position - position).length() < SAME_PLACE_DISTANCE) return true;
    }
    return false;
}

<*
 Gives each loaded domain whose asset is not there.

 @param [&inout] self
 @param [&inout] missing : "loses what it had"
*>
fn void World.find_missing_domains(&self, List{ecs::MissingDomain}* missing)
{
    missing.clear();
    foreach (loaded : self.domains)
    {
        if (catch assets::try_get(self.assets, loaded.asset)) missing.push({ loaded.asset, loaded.position });
    }
}

// --- Private API ---

module magic::ecs @private;
import std::collections::list, magic;

<*
 Makes the world a user of the asset of the domain, or says in the log why it cannot be one.

 @param [&inout] self
 @param [&inout] domain
*>
fn void World.load_asset(&self, ecs::DomainEntities* domain)
{
    assets::load(self.assets, &domain.asset);
    domain.is_unknown = domain.asset.has_failed() && !self.assets.has_file(domain.asset.asset_id());
}

<*
 Makes the entities of the file, and takes the version of the asset.

 @param [&inout] self
 @param [&inout] domain : "with no entities; what it has is not freed"
 @param [&in] asset
*>
fn void World.make_entities(&self, ecs::DomainEntities* domain, assets::Domain* asset)
{
    Allocator allocator = self.domains.allocator;
    domain.version = assets::try_version(self.assets, domain.asset) ?? 0;
    domain.entities = alloc::new_array(allocator, ecs::Entity, asset.entities.len);
    domain.assets = {};
    domain.assets.init(allocator, 0);
    foreach (i, text : asset.entities) domain.entities[i] = self.create_entity_from(text, domain);
}

<*
 Deletes the entities, and stops the use of their assets.

 @param [&inout] self
 @param [&inout] domain
*>
fn void World.free_entities(&self, ecs::DomainEntities* domain)
{
    foreach (entity : domain.entities) self.delete(entity);
    assets::unload(self.assets, domain.assets.array_view());
    domain.assets.free();
    alloc::free(self.domains.allocator, domain.entities);
}
