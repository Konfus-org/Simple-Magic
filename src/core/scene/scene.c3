<* The scene: the realm that the app shows, and the entities of its domains in the world. *>
module magic::scene;
import std::collections::list, magic;

// --- Constants and faults ---

<* No realm is open, or the open one does not have the domain. *>
excuse NOT_IN_REALM;

// --- Types ---

<*
 The realm that is open and its loaded domains:

     app.scene.try_open(forest)!;
     app.scene.try_load(forest_edge)!; // Its entities are now in `app.world`.
     app.scene.unload(forest_edge); // And now they are gone.

 A warm reload empties the scene as it empties the world, so fill it in the `on_init` hook of the program. Close the
 scene before you unload the ECS gem, because its entities go with that gem.
*>
struct Scene
{
    assets::Registry* assets; // Not owned.
    ecs::World* world; // Not owned.
    assets::Handle{assets::Realm} realm; // The scene is its user. The id is 0 if no realm is open.
    List{scene::LoadedDomain} domains;
}

<* A domain that the scene is a user of, and the entities that it put in the world. *>
struct LoadedDomain
{
    assets::Handle{assets::Domain} domain;
    ecs::Entity[] entities; // Owned.
    ulong version; // Of the asset that the entities come from.
    ulong realm_version; // Of the realm that gave them their place.
}

// --- Public API ---

<*
 @param [&inout] self
 @param [&inout] assets : "must stay in memory until the scene is free"
 @param [&inout] world : "must stay in memory until the scene is free"
*>
fn void Scene.init(&self, Allocator allocator, assets::Registry* assets, ecs::World* world)
{
    *self = { .assets = assets, .world = world };
    self.domains.init(allocator, 0);
}

<*
 Closes the realm and frees the scene.

 @param [&inout] self
*>
fn void Scene.free(&self)
{
    self.close();
    self.domains.free();
}

<*
 Opens `realm` in place of the one that is open, with none of its domains. If it does not load, the scene stays as it
 is.

 @param [&inout] self
 @return? assets::NOT_LOADED
*>
fn void? Scene.try_open(&self, assets::Handle{assets::Realm} realm)
{
    // Before the close, so that a realm that opens again does not load again.
    assets::try_load(self.assets, realm)!;
    self.close();
    self.realm = realm;
}

<*
 Unloads each domain, then the realm.

 @param [&inout] self
*>
fn void Scene.close(&self)
{
    while (self.domains.len()) self.unload(self.domains[0].domain);
    if (self.realm.id) assets::unload(self.assets, self.realm);
    self.realm = {};
}

<*
 Gives the realm that is open, or null.

 @param [&inout] self
 @return "not owned, valid until the end of the frame or a close"
*>
fn assets::Realm* Scene.current(&self)
{
    if (!self.realm.id) return null;
    return assets::try_get(self.assets, self.realm) ?? null;
}

<*
 Puts the entities of `domain` in the world, at the place that the realm gives it. A loaded domain stays as it is.

 @param [&inout] self
 @return? NOT_IN_REALM, assets::NOT_LOADED
*>
fn void? Scene.try_load(&self, assets::Handle{assets::Domain} domain)
{
    if (self.is_loaded(domain)) return;
    maths::Vector3 corner = self.try_find_corner(domain)!;

    assets::Domain* asset = assets::try_load(self.assets, domain)!;
    self.domains.push({
        .domain = domain,
        .entities = self.add_entities(asset, corner),
        .version = assets::try_version(self.assets, domain) ?? 0,
        .realm_version = assets::try_version(self.assets, self.realm) ?? 0,
    });
}

<*
 Deletes the entities that `domain` put in the world. One that is not loaded stays so.

 @param [&inout] self
*>
fn void Scene.unload(&self, assets::Handle{assets::Domain} domain)
{
    foreach (i, loaded : self.domains)
    {
        if (loaded.domain.id != domain.id) continue;
        self.delete_entities(loaded.entities);
        self.domains.remove_at(i);
        assets::unload(self.assets, domain);
        return;
    }
}

<*
 Makes the entities of a domain again if its asset or the realm loaded again, such as after a reload of the gem that
 loads it. The app calls it in each frame.

 @param [&inout] self
*>
fn void Scene.update(&self)
{
    foreach (&loaded : self.domains)
    {
        // The old entities stay if the domain does not load now, or if the realm has it no longer.
        ulong? version = assets::try_version(self.assets, loaded.domain);
        ulong? realm_version = assets::try_version(self.assets, self.realm);
        if (catch version, realm_version) continue;
        if (version == loaded.version && realm_version == loaded.realm_version) continue;
        assets::Domain*? asset = assets::try_get(self.assets, loaded.domain);
        maths::Vector3? corner = self.try_find_corner(loaded.domain);
        if (catch asset, corner) continue;

        self.delete_entities(loaded.entities);
        loaded.entities = self.add_entities(asset, corner);
        loaded.version = version;
        loaded.realm_version = realm_version;
    }
}

<* @param [&in] self *>
fn bool Scene.is_loaded(&self, assets::Handle{assets::Domain} domain)
{
    foreach (loaded : self.domains)
    {
        if (loaded.domain.id == domain.id) return true;
    }
    return false;
}

// --- Private API ---

module magic::scene @private;
import std::collections::list, magic;

<*
 Gives the place of the corner of `domain`, in metres.

 @param [&inout] self
 @return? NOT_IN_REALM
*>
fn maths::Vector3? Scene.try_find_corner(&self, assets::Handle{assets::Domain} domain)
{
    assets::Realm* realm = self.current();
    if (!realm) return NOT_IN_REALM~;
    foreach (place : realm.domains)
    {
        if (place.domain.id == domain.id) return (maths::Vector3)place.cell * realm.domain_size;
    }
    return NOT_IN_REALM~;
}

<*
 @param [&inout] self
 @param [&in] domain
 @return "owned by the caller, who gives it to `delete_entities`"
*>
fn ecs::Entity[] Scene.add_entities(&self, assets::Domain* domain, maths::Vector3 corner)
{
    ecs::Entity[] made = alloc::new_array(self.domains.allocator, ecs::Entity, domain.entities.len);
    foreach (i, &entity : domain.entities) made[i] = self.add_entity(entity, corner);
    return made;
}

<*
 Deletes the entities from the world, and frees the array.

 @param [&inout] self
 @param [in] entities
*>
fn void Scene.delete_entities(&self, ecs::Entity[] entities)
{
    foreach (entity : entities) self.world.delete(entity);
    alloc::free(self.domains.allocator, entities);
}

<*
 @param [&inout] self
 @param [&in] entity
 @return "NO_ENTITY if no ECS gem is loaded"
*>
fn ecs::Entity Scene.add_entity(&self, assets::DomainEntity* entity, maths::Vector3 corner)
{
    ecs::Entity made = self.world.create();
    components::Transform transform = entity.transform;
    transform.position += corner;
    self.world.set(made, transform);
    if (entity.has_renderer) self.world.set(made, entity.renderer);
    if (entity.has_camera) self.world.set(made, entity.camera);
    return made;
}
