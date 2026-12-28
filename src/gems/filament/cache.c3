<* What the GPU has of the assets that the gem draws. *>
module filament @private;
import std::collections::map, filament_c, magic;

// --- Types ---

<*
 The models, the materials and the textures on the GPU, by the id of their asset. Each one is there from the first draw
 to the first frame in which its asset is gone or has a new version.
*>
struct Cache
{
    Allocator allocator;
    assets::Registry* assets; // Not owned.
    filament_c::State state; // Not owned.
    HashMap{ulong, filament::GpuModel} models;
    HashMap{ulong, filament::GpuMaterial} materials;
    HashMap{ulong, filament::GpuTexture} textures;
    filament_c::Material default_material; // Null until the first use. Owned.
}

struct GpuModel
{
    filament::GpuMesh[] meshes; // Owned.
    ulong version; // Of the asset.
}

struct GpuMesh
{
    filament_c::Mesh buffers; // Null for a mesh that is not drawn. Owned.
    uint material_slot;
}

struct GpuMaterial
{
    filament_c::Material instance; // Owned.
    assets::Handle{assets::Texture} color_map;
    ulong color_map_version; // 0 if the texture is not there.
    ulong version; // Of the asset.
}

struct GpuTexture
{
    filament_c::Texture pixels; // Null if the GPU cannot have the picture. Owned.
    ulong version; // Of the asset.
}

// --- Private API ---

<*
 @param [&inout] self
 @param [&inout] assets : "must stay in memory until the cache is free"
*>
fn void Cache.init(&self, Allocator allocator, assets::Registry* assets)
{
    *self = { .allocator = allocator, .assets = assets };
    self.models.init(allocator);
    self.materials.init(allocator);
    self.textures.init(allocator);
}

<*
 Frees the cache, which must be clear.

 @param [&inout] self
*>
fn void Cache.free(&self)
{
    self.models.free();
    self.materials.free();
    self.textures.free();
    *self = {};
}

<*
 Gives the meshes of a model, and makes them if they are not there.

 @param [&inout] self
 @return "not owned, valid until the next model"
 @return? assets::NOT_LOADED
*>
fn filament::GpuModel*? Cache.try_model(&self, assets::Handle{assets::Model} handle)
{
    if (try known = self.models.get_ref(handle.id)) return known;

    assets::Model* model = assets::try_get(self.assets, handle)!;
    filament::GpuModel made = {
        .meshes = alloc::new_array(self.allocator, filament::GpuMesh, model.meshes.len),
        .version = self.version_of(handle),
    };
    foreach (i, &mesh : model.meshes)
    {
        if (!mesh.indices.len) continue; // Filament refuses a mesh with no triangle.
        made.meshes[i] = {
            .buffers = filament_c::create_mesh(
                self.state,
                mesh.vertices.ptr,
                (uint)mesh.vertices.len,
                mesh.indices.ptr,
                (uint)mesh.indices.len
            ),
            .material_slot = mesh.material_slot,
        };
    }
    self.models.set(handle.id, made);
    return self.models.get_ref(handle.id);
}

<*
 Gives the material, or the default one if the asset is not there.

 @param [&inout] self
*>
fn filament_c::Material Cache.material(&self, assets::Handle{assets::Material} handle)
{
    if (try known = self.materials.get_ref(handle.id)) return known.instance;

    assets::Material*? material = assets::try_get(self.assets, handle);
    if (catch material) return self.plain();
    filament::GpuMaterial made = {
        .color_map = material.color_map,
        .color_map_version = self.version_of(material.color_map),
        .version = self.version_of(handle),
        .instance = self.create_material(material),
    };
    self.materials.set(handle.id, made);
    return made.instance;
}

<*
 Gives the material of a slot that has none.

 @param [&inout] self
*>
fn filament_c::Material Cache.plain(&self)
{
    if (!self.default_material)
    {
        assets::Material plain = assets::DEFAULT_MATERIAL;
        self.default_material = self.create_material(&plain);
    }
    return self.default_material;
}

<*
 @param [&inout] self
 @param [&in] material
*>
fn filament_c::Material Cache.create_material(&self, assets::Material* material)
{
    return filament_c::create_material(
        self.state,
        (float*)&material.color,
        material.metallic,
        material.roughness,
        self.texture(material.color_map)
    );
}

<*
 Gives the texture, or null if the asset is not there.

 @param [&inout] self
*>
fn filament_c::Texture Cache.texture(&self, assets::Handle{assets::Texture} handle)
{
    if (try known = self.textures.get_ref(handle.id)) return known.pixels;

    assets::Texture*? texture = assets::try_get(self.assets, handle);
    if (catch texture) return {};
    filament::GpuTexture made = {
        .pixels = filament_c::create_texture(self.state, texture.pixels.ptr, texture.width, texture.height),
        .version = self.version_of(handle),
    };
    self.textures.set(handle.id, made);
    return made.pixels;
}

<*
 Destroys what is from an asset that is gone or has a new version. Call it before the draws of a frame.

 @param [&inout] self
*>
fn void Cache.drop_old(&self) => @pool()
{
    foreach (id : self.models.tkeys())
    {
        filament::GpuModel model = self.models.get(id) ?? {};
        if (model.version == self.version_of((assets::Handle{assets::Model}){ id })) continue;
        self.destroy_model(model);
        self.models.remove(id);
    }
    // Before the textures, which they use.
    foreach (id : self.materials.tkeys())
    {
        filament::GpuMaterial material = self.materials.get(id) ?? {};
        bool is_new = material.version == self.version_of((assets::Handle{assets::Material}){ id })
            && material.color_map_version == self.version_of(material.color_map);
        if (is_new) continue;
        self.destroy_material(material.instance);
        self.materials.remove(id);
    }
    foreach (id : self.textures.tkeys())
    {
        filament::GpuTexture texture = self.textures.get(id) ?? {};
        if (texture.version == self.version_of((assets::Handle{assets::Texture}){ id })) continue;
        filament_c::destroy_texture(self.state, texture.pixels);
        self.textures.remove(id);
    }
}

<*
 Destroys all that is on the GPU.

 @param [&inout] self
*>
fn void Cache.clear(&self)
{
    self.models.@each(; ulong id, filament::GpuModel model) { self.destroy_model(model); };
    self.materials.@each(; ulong id, filament::GpuMaterial material) { self.destroy_material(material.instance); };
    if (self.default_material) self.destroy_material(self.default_material);
    self.textures.@each(; ulong id, filament::GpuTexture texture)
    {
        filament_c::destroy_texture(self.state, texture.pixels);
    };
    self.models.clear();
    self.materials.clear();
    self.textures.clear();
    self.default_material = {};
}

<* @param [&inout] self *>
fn void Cache.destroy_model(&self, filament::GpuModel model)
{
    self.remove_draws();
    foreach (mesh : model.meshes)
    {
        if (mesh.buffers) filament_c::destroy_mesh(self.state, mesh.buffers);
    }
    alloc::free(self.allocator, model.meshes);
}

<* @param [&inout] self *>
fn void Cache.destroy_material(&self, filament_c::Material material)
{
    self.remove_draws();
    filament_c::destroy_material(self.state, material);
}

<*
 Removes the drawables of the last frame, which can use what goes away. This is rare: a domain came or went.

 @param [&inout] self
*>
fn void Cache.remove_draws(&self)
{
    filament_c::start_draws(self.state);
    filament_c::end_draws(self.state);
}

<*
 Gives the version of the asset, or 0 if it is not there. This loads an asset again whose loader changed.

 @param [&inout] self
*>
macro ulong Cache.version_of(&self, handle) => assets::try_version(self.assets, handle) ?? 0;
