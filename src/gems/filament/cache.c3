<* What the GPU has of the assets that the gem draws. *>
module filament @private;
import std::collections::map, filament_c, magic;

// --- Constants and faults ---

<* The name of the texture of a shader that has directions and not colours. *>
const ZString NORMAL_MAP = "normal_map";

// --- Types ---

<*
 The models, the materials, the shaders and the textures on the GPU, by the id of their asset. Each one is there from
 the first draw to the first frame in which its asset is gone or has a new version.
*>
struct Cache
{
    Allocator allocator;
    assets::Registry* assets; // Not owned.
    filament_c::State state; // Not owned.
    HashMap{ulong, filament::GpuModel} models;
    HashMap{ulong, filament::GpuMaterial} materials;
    HashMap{ulong, filament::GpuShader} shaders;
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
    ulong uses; // A hash of the versions of the assets that the material uses.
    ulong version; // Of the asset.
}

struct GpuShader
{
    filament_c::Shader program; // Null if Filament cannot use the shader. Owned.
    ulong version; // Of the asset.
}

struct GpuTexture
{
    filament_c::Texture colors; // Null if the GPU cannot have the picture, or if nothing uses it so. Owned.
    filament_c::Texture normals; // The same for a normal map, whose numbers are not colours. Owned.
    ulong version; // Of the asset.
    bool has_colors; // False before the first use as colours.
    bool has_normals;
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
    self.shaders.init(allocator);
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
    self.shaders.free();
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
        .uses = self.uses_of(material),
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
    filament_c::Shader shader = self.shader(material.shader);
    filament_c::Material made = filament_c::create_material(
        self.state,
        shader,
        (float*)&material.color,
        material.metallic,
        material.roughness,
        self.texture(material.color_map)
    );
    if (material.normal_map.id) // A shader does not need to have it.
    {
        filament_c::set_texture(self.state, made, NORMAL_MAP, self.texture(material.normal_map, false));
    }
    if (material.shader.id && !shader) return made; // The log says why there is no shader.
    foreach (value : material.values) @pool()
    {
        if (filament_c::set_value(made, value.name.zstr_tcopy(), value.numbers.ptr, (uint)value.numbers.len)) continue;
        self.assets.log.warn(
            "The shader %d has no parameter '%s' with %d number(s).",
            material.shader.id,
            value.name,
            value.numbers.len
        );
    };
    foreach (picture : material.textures) @pool()
    {
        filament_c::Texture pixels = self.texture(picture.texture, picture.name != NORMAL_MAP);
        if (filament_c::set_texture(self.state, made, picture.name.zstr_tcopy(), pixels)) continue;
        self.assets.log.warn("The shader %d has no texture '%s'.", material.shader.id, picture.name);
    };
    return made;
}

<*
 Gives the shader, or null for the one of the gem.

 @param [&inout] self
*>
fn filament_c::Shader Cache.shader(&self, assets::Handle{assets::Shader} handle)
{
    if (try known = self.shaders.get_ref(handle.id)) return known.program;

    assets::Shader*? shader = assets::try_get(self.assets, handle);
    if (catch shader) return {};
    @pool()
    {
        ZString name = string::tformat_zstr("%d", handle.id);
        filament::GpuShader made = {
            .program = filament_c::create_shader(self.state, name, shader.code.ptr, shader.code.len),
            .version = self.version_of(handle),
        };
        self.shaders.set(handle.id, made);
        return made.program;
    };
}

<*
 Says if the material is made from the assets as they are now.

 @param [&inout] self
*>
fn bool Cache.is_new(&self, filament::GpuMaterial material, assets::Handle{assets::Material} handle)
{
    if (material.version != self.version_of(handle)) return false;
    assets::Material*? asset = assets::try_get(self.assets, handle);
    if (catch asset) return false;
    return material.uses == self.uses_of(asset);
}

<*
 Gives a hash of the versions of the assets that the material uses. It changes when one of them goes or loads again.

 @param [&inout] self
 @param [&in] material
*>
fn ulong Cache.uses_of(&self, assets::Material* material)
{
    // One at a time: two versions that go up together can have the same XOR as before.
    ulong uses = add_use(0, self.version_of(material.color_map));
    uses = add_use(uses, self.version_of(material.normal_map));
    uses = add_use(uses, self.version_of(material.shader));
    foreach (picture : material.textures) uses = add_use(uses, self.version_of(picture.texture));
    return uses;
}

<* The step of the hash FNV-1a, with a version in place of a byte. *>
fn ulong add_use(ulong uses, ulong version) => (uses ^ version) * 0x100_0000_01b3;

<*
 Gives the texture, or null if the asset is not there.

 @param [&inout] self
*>
fn filament_c::Texture Cache.texture(&self, assets::Handle{assets::Texture} handle, bool is_color = true)
{
    filament::GpuTexture known = self.textures.get(handle.id) ?? {};
    if (is_color ? known.has_colors : known.has_normals) return is_color ? known.colors : known.normals;

    assets::Texture*? texture = assets::try_get(self.assets, handle);
    if (catch texture) return {};
    filament_c::Texture made =
        filament_c::create_texture(self.state, texture.pixels.ptr, texture.width, texture.height, is_color);
    known.version = self.version_of(handle);
    if (is_color)
    {
        known.colors = made;
        known.has_colors = true;
    }
    else
    {
        known.normals = made;
        known.has_normals = true;
    }
    self.textures.set(handle.id, known);
    return made;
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
    // Before the shaders and the textures, which they use.
    foreach (id : self.materials.tkeys())
    {
        filament::GpuMaterial material = self.materials.get(id) ?? {};
        if (self.is_new(material, { id })) continue;
        self.destroy_material(material.instance);
        self.materials.remove(id);
    }
    foreach (id : self.shaders.tkeys())
    {
        filament::GpuShader shader = self.shaders.get(id) ?? {};
        if (shader.version == self.version_of((assets::Handle{assets::Shader}){ id })) continue;
        filament_c::destroy_shader(self.state, shader.program);
        self.shaders.remove(id);
    }
    foreach (id : self.textures.tkeys())
    {
        filament::GpuTexture texture = self.textures.get(id) ?? {};
        if (texture.version == self.version_of((assets::Handle{assets::Texture}){ id })) continue;
        self.destroy_texture(texture);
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
    self.shaders.@each(; ulong id, filament::GpuShader shader)
    {
        filament_c::destroy_shader(self.state, shader.program);
    };
    self.textures.@each(; ulong id, filament::GpuTexture texture) { self.destroy_texture(texture); };
    self.models.clear();
    self.materials.clear();
    self.shaders.clear();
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
fn void Cache.destroy_texture(&self, filament::GpuTexture texture)
{
    filament_c::destroy_texture(self.state, texture.colors);
    filament_c::destroy_texture(self.state, texture.normals);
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
