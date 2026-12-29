<* The domain asset: a part of a realm, with the entities that are there. *>
module magic::assets;
import std::encoding::json, magic, magic::ecs::components;

// --- Constants and faults ---

<* An entity has more materials than `components::MAX_MATERIALS`. *>
excuse BAD_DOMAIN;

// --- Types ---

<*
 A part of a realm that the game loads and unloads as one. It is a user of each model and material of its entities.
 A `.domain` file has its fields in JSON, with a number for each asset and three angles in degrees for a rotation:

     {
         "entities": [
             {
                 "transform": { "position": [2, 0, 3], "rotation": [0, 90, 0], "scale": [1, 1, 1] },
                 "renderer": { "model": 1, "materials": [2] }
             },
             { "transform": { "position": [0, 2, -8] }, "camera": { "field_of_view": 60, "near": 0.1, "far": 500 } }
         ]
     }

 The angles are the ones of `maths::rotation`. A field that the file leaves out has its default.
*>
struct Domain
{
    assets::DomainEntity[] entities; // Owned.
}

<* The components of one entity of a domain. *>
struct DomainEntity
{
    components::Renderer renderer;
    components::Transform transform; // From the corner of the domain.
    components::Camera camera;
    bool has_renderer;
    bool has_camera;
}

// --- Public API ---

<* Makes the loader of `.domain` files, which each app has. *>
fn assets::Loader domain_loader()
{
    return loader{Domain}({ "domain" }, &try_load_domain, &free_domain);
}

// --- Private API ---

module magic::assets @private;
import std::encoding::json, magic, magic::ecs::components;

<* What a `.domain` file has. A pointer is null for a part that the file leaves out. *>
struct DomainFile @private
{
    assets::EntityFile[] entities; // Not owned.
}

struct EntityFile @private
{
    assets::TransformFile* transform; // Not owned.
    assets::RendererFile* renderer; // Not owned.
    assets::CameraFile* camera; // Not owned.
}

struct TransformFile @private
{
    maths::Vector3* position; // Not owned.
    maths::Vector3* rotation; // Not owned.
    maths::Vector3* scale; // Not owned.
}

struct RendererFile @private
{
    ulong[] materials; // Not owned.
    ulong model;
}

struct CameraFile @private
{
    float* field_of_view; // Not owned.
    float* near; // Not owned.
    float* far; // Not owned.
}

<*
 @param [&in] source
 @param [&inout] domain
*>
fn void? try_load_domain(assets::Source* source, assets::Domain* domain) => @pool()
{
    assets::DomainFile file = json::unmarshal(tmem, (String)source.data, assets::DomainFile)!;
    foreach (entity : file.entities)
    {
        if (entity.renderer && entity.renderer.materials.len > components::MAX_MATERIALS) return BAD_DOMAIN~;
    }

    domain.entities = alloc::new_array(source.registry.allocator, assets::DomainEntity, file.entities.len);
    foreach (i, &entity : domain.entities)
    {
        assets::EntityFile* from = &file.entities[i];
        entity.transform = transform_of(from.transform);
        if (from.camera)
        {
            entity.camera = camera_of(from.camera);
            entity.has_camera = true;
        }
        if (from.renderer)
        {
            entity.renderer = load_renderer(source.registry, from.renderer);
            entity.has_renderer = true;
        }
    }
}

<*
 @param [&inout] registry
 @param [&inout] domain
*>
fn void free_domain(assets::Registry* registry, assets::Domain* domain)
{
    foreach (entity : domain.entities)
    {
        if (entity.renderer.model.id) assets::unload(registry, entity.renderer.model);
        foreach (material : entity.renderer.materials)
        {
            if (material.id) assets::unload(registry, material);
        }
    }
    alloc::free(registry.allocator, domain.entities);
}

<* @param [in] file *>
fn components::Transform transform_of(assets::TransformFile* file)
{
    components::Transform transform = components::DEFAULT_TRANSFORM;
    if (!file) return transform;
    if (file.position) transform.position = *file.position;
    if (file.rotation) transform.rotation = maths::rotation(...*file.rotation);
    if (file.scale) transform.scale = *file.scale;
    return transform;
}

<* @param [&in] file *>
fn components::Camera camera_of(assets::CameraFile* file)
{
    components::Camera camera = components::DEFAULT_CAMERA;
    if (file.field_of_view) camera.field_of_view = *file.field_of_view;
    if (file.near) camera.near = *file.near;
    if (file.far) camera.far = *file.far;
    return camera;
}

<*
 Loads the assets that the entity shows. One that does not load leaves its slot empty and not the domain, because one
 bad file must not take a whole part of the realm away.

 @param [&inout] registry
 @param [&in] file
*>
fn components::Renderer load_renderer(assets::Registry* registry, assets::RendererFile* file)
{
    components::Renderer renderer = { .model = { file.model } };
    if (!@ok(assets::try_load(registry, renderer.model))) renderer.model = {};
    foreach (i, id : file.materials)
    {
        renderer.materials[i] = { id };
        if (!@ok(assets::try_load(registry, renderer.materials[i]))) renderer.materials[i] = {};
    }
    return renderer;
}
