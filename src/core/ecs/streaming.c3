<* The realm of the world: which of its domains are loaded, and the entities that come from its files. *>
module magic::ecs;
import std::collections::list, magic;

// --- Constants and faults ---

<*
 A domain unloads at this many times the stream distance. A camera that goes to and fro at the stream distance thus
 does not load the domain again and again.
*>
const float UNLOAD_FACTOR = 1.25;

// --- Types ---

<* What the world made from one file. *>
struct FileEntities @private
{
    ecs::Entity[] entities; // Owned.
    List{ulong} assets; // The ids of the assets that the components use, one for each user. Owned.
}

<* A domain of the realm that the world is a user of. *>
struct LoadedDomain @private
{
    assets::Handle{assets::Domain} domain;
    ecs::FileEntities made;
    ulong version; // Of the asset that `made` comes from.
    bool has_failed; // The world tries it again after the camera was far from it, or when the realm changes.
}

// --- Public API ---

<*
 Shows `realm` in place of the one that is there: its globals now, and its domains as the camera comes near them. A
 realm with no `stream_distance` loads each domain now. If the realm does not load, the world stays as it is.

     app.world.try_load(forest)!;
     app.world.globals.push(weather); // An entity that also goes when the realm goes.
     app.world.unload();

 The world unloads a domain that the camera is far from, and a change of its entities is then lost. Any other entity
 that the game made stays until the game deletes it.

 @param [&inout] self
 @return? assets::NOT_LOADED
*>
fn void? World.try_load(&self, assets::Handle{assets::Realm} realm)
{
    // Before the unload, so that a realm that is there already does not load again.
    assets::Realm* asset = assets::try_load(self.assets, realm)!;
    self.unload();
    self.realm = realm;
    self.show_realm(asset);
}

<*
 Deletes the globals and the entities of each domain, and unloads the realm.

 @param [&inout] self
*>
fn void World.unload(&self)
{
    self.unload_domains();
    self.drop(self.realm_globals);
    self.realm_globals = {};
    foreach (entity : self.globals) self.delete(entity);
    self.globals.clear();
    if (self.realm.id) assets::unload(self.assets, self.realm);
    self.realm = {};
}

<*
 Loads and unloads the domains around the camera, one load in each call. Makes the entities of a file again if its asset
 loaded again. The app calls it in each frame.

 @param [&inout] self
*>
fn void World.update(&self)
{
    if (!self.realm.id) return;
    // What is there stays if the realm does not load now, such as when a gem that loads it is gone.
    assets::Realm*? realm = assets::try_get(self.assets, self.realm);
    if (catch realm) return;
    if (self.realm_version != assets::try_version(self.assets, self.realm) ?? 0)
    {
        self.show_realm(realm);
        return;
    }

    foreach (&loaded : self.domains)
    {
        if (!loaded.has_failed) self.refresh(realm, loaded);
    }
    maths::Vector3? eye = self.try_find_eye();
    if (try eye && realm.stream_distance > 0) self.stream(realm, eye);
}

// --- Private API ---

module magic::ecs @private;
import std::collections::list, magic, magic::ecs::components;

struct Eye
{
    components::Transform* transform; // Not owned.
    components::Camera* camera; // Not owned.
}

<*
 Makes the globals of the realm, and its domains if it does not stream, in place of what the world made from the realm
 before.

 @param [&inout] self
 @param [&in] realm
*>
fn void World.show_realm(&self, assets::Realm* realm) => @pool()
{
    self.unload_domains();
    ecs::FileEntities old = self.realm_globals;
    self.realm_globals = self.create_all(realm.globals, {}, string::tformat("realm %d", self.realm.id));
    foreach (entity : old.entities) self.globals.remove_item(entity);
    self.drop(old);
    foreach (entity : self.realm_globals.entities) self.globals.push(entity);
    self.realm_version = assets::try_version(self.assets, self.realm) ?? 0;

    if (realm.stream_distance > 0) return;
    foreach (place : realm.domains) self.load_domain(realm, place);
}

<*
 Unloads the domains that are far from `eye`, and loads the nearest one that is missing.

 @param [&inout] self
 @param [&in] realm
*>
fn void World.stream(&self, assets::Realm* realm, maths::Vector3 eye)
{
    assets::DomainPlace* next;
    float nearest = realm.stream_distance;
    foreach (&place : realm.domains)
    {
        float distance = realm.distance_to(place.cell, eye);
        sz at = self.find_domain(place.domain);
        if (at >= 0)
        {
            if (distance > realm.stream_distance * UNLOAD_FACTOR) self.unload_domain(at);
            continue;
        }
        if (distance > nearest) continue;
        nearest = distance;
        next = place;
    }
    if (next) self.load_domain(realm, *next);
}

<*
 @param [&inout] self
 @param [&in] realm
*>
fn void World.load_domain(&self, assets::Realm* realm, assets::DomainPlace place)
{
    ecs::LoadedDomain loaded = { .domain = place.domain };
    assets::Domain*? domain = assets::try_load(self.assets, place.domain);
    if (try domain)
    {
        loaded.made = self.create_domain(domain, place.domain, realm.corner_of(place.cell));
        loaded.version = assets::try_version(self.assets, place.domain) ?? 0;
        self.log.trace("Loaded the domain %d.", place.domain.id);
    }
    else
    {
        loaded.has_failed = true; // The log of the assets says why.
    }
    self.domains.push(loaded);
}

<* @param [&inout] self *>
fn void World.unload_domain(&self, sz at)
{
    ecs::LoadedDomain loaded = self.domains[at];
    self.domains.remove_at(at);
    if (loaded.has_failed) return;
    self.drop(loaded.made);
    assets::unload(self.assets, loaded.domain);
    self.log.trace("Unloaded the domain %d.", loaded.domain.id);
}

<* @param [&inout] self *>
fn void World.unload_domains(&self)
{
    while (self.domains.len()) self.unload_domain((sz)self.domains.len() - 1);
}

<*
 Makes the entities of a domain again if its asset loaded again.

 @param [&inout] self
 @param [&in] realm
 @param [&inout] loaded
*>
fn void World.refresh(&self, assets::Realm* realm, ecs::LoadedDomain* loaded)
{
    ulong version = assets::try_version(self.assets, loaded.domain) ?? loaded.version;
    if (version == loaded.version) return;
    assets::Domain*? domain = assets::try_get(self.assets, loaded.domain);
    if (catch domain) return;
    foreach (place : realm.domains)
    {
        if (place.domain.id != loaded.domain.id) continue;
        // Before the drop, so that an asset that both need stays loaded.
        ecs::FileEntities made = self.create_domain(domain, loaded.domain, realm.corner_of(place.cell));
        self.drop(loaded.made);
        loaded.made = made;
        loaded.version = version;
        return;
    }
}

<*
 @param [&inout] self
 @param [&in] domain
*>
fn ecs::FileEntities World.create_domain(
    &self,
    assets::Domain* domain,
    assets::Handle{assets::Domain} handle,
    maths::Vector3 corner
) => @pool()
{
    return self.create_all(domain.entities, corner, string::tformat("domain %d", handle.id));
}

<*
 @param [&inout] self
 @param [in] texts : "the JSON of each entity"
 @param corner : "what the positions start from"
 @param source : "the file, for the log"
 @return "owned by the caller, who gives it to `drop`"
*>
fn ecs::FileEntities World.create_all(&self, assets::Json[] texts, maths::Vector3 corner, String source)
{
    ecs::FileEntities made = { .entities = alloc::new_array(self.globals.allocator, ecs::Entity, texts.len) };
    made.assets.init(self.globals.allocator, 0);
    foreach (i, text : texts)
    {
        made.entities[i] = self.create_from(text, source, &made.assets);
        components::Transform* transform = self.get(made.entities[i], components::Transform);
        if (transform) transform.position += corner;
    }
    return made;
}

<*
 Deletes the entities, and stops the use of their assets.

 @param [&inout] self
*>
fn void World.drop(&self, ecs::FileEntities made)
{
    if (!made.assets.is_initialized()) return;
    foreach (entity : made.entities) self.delete(entity);
    assets::unload_ids(self.assets, made.assets.array_view());
    made.assets.free();
    alloc::free(self.globals.allocator, made.entities);
}

<*
 @param [&in] self
 @return "the place in `domains`, or -1"
*>
fn sz World.find_domain(&self, assets::Handle{assets::Domain} domain)
{
    foreach (i, loaded : self.domains)
    {
        if (loaded.domain.id == domain.id) return i;
    }
    return -1;
}

<*
 Gives the place of the first camera.

 @param [&inout] self
 @return? NOT_FOUND
*>
fn maths::Vector3? World.try_find_eye(&self)
{
    self.@each(Eye; ecs::Entity entity, Eye it) { return it.transform.position; };
    return NOT_FOUND~;
}
