<* The registry of what the GPU has. It is for the GPU what `assets::Registry` is for the files. *>
module magic::graphics;
import std::collections::list, std::collections::map, magic;

// --- Types ---

<*
 The copy of each asset that the renderer drew, by the id of the asset. A copy is there from its first use to the first
 frame in which its asset is gone or has a new version.
*>
struct Resources
{
    Allocator allocator;
    graphics::Renderer* renderer; // Not owned.
    assets::Registry* assets; // Not owned.
    HashMap{ulong, graphics::MeshCopy} meshes;
    HashMap{ulong, graphics::Material} materials; // Each one owns the slice of its `textures`.
    HashMap{ulong, graphics::ShaderCopy} shaders;
    HashMap{ulong, graphics::TextureCopy} textures;

    // The copies that a new version replaced. The renderer can use them until the end of the next scene.
    List{graphics::Mesh} old_meshes;
    List{graphics::Shader} old_shaders;
    List{graphics::Texture} old_textures;
}

struct MeshCopy @private
{
    graphics::Mesh mesh;
    ulong version; // Of the asset.
}

struct ShaderCopy @private
{
    graphics::Shader shader;
    ulong version; // Of the asset.
}

struct TextureCopy @private
{
    graphics::Texture colors;
    graphics::Texture normals; // The same picture for a normal map, whose numbers are not colours.
    bool has_colors; // Also true for a picture that the renderer cannot have, so that it is asked only one time.
    bool has_normals;
    bool is_target; // `colors` is from `make_texture`, and there are no `normals`.
    bool is_refused; // The log has the error of a camera that wants to draw into a picture.
    ulong version; // Of the asset.
}

// --- Public API ---

<*
 @param [&inout] self
 @param [&inout] renderer : "must stay in memory until `free`"
 @param [&inout] assets : "must stay in memory until `free`"
*>
fn void Resources.init(&self, Allocator allocator, graphics::Renderer* renderer, assets::Registry* assets)
{
    *self = { .allocator = allocator, .renderer = renderer, .assets = assets };
    self.meshes.init(allocator);
    self.materials.init(allocator);
    self.shaders.init(allocator);
    self.textures.init(allocator);
    self.old_meshes.init(allocator, 0);
    self.old_shaders.init(allocator, 0);
    self.old_textures.init(allocator, 0);
}

<*
 @param [&inout] self
 @require !self.has_copies() : "call `clear` first, while the renderer is open"
*>
fn void Resources.free(&self)
{
    self.meshes.free();
    self.materials.free();
    self.shaders.free();
    self.textures.free();
    self.old_meshes.free();
    self.old_shaders.free();
    self.old_textures.free();
    *self = {};
}

<*
 Drops each copy. A renderer calls it before it closes a GPU that is gone.

 @param [&inout] self
*>
fn void Resources.clear(&self)
{
    if (!self.has_copies()) return;

    // A scene with nothing in it, after which the renderer uses no copy.
    self.renderer.api.begin_scene(self.renderer);
    self.renderer.api.end_scene(self.renderer);

    self.meshes.@each(; ulong id, graphics::MeshCopy copy) { self.old_meshes.push(copy.mesh); };
    self.materials.@each(; ulong id, graphics::Material material) { alloc::free(self.allocator, material.textures); };
    self.shaders.@each(; ulong id, graphics::ShaderCopy copy) { self.old_shaders.push(copy.shader); };
    self.textures.@each(; ulong id, graphics::TextureCopy copy)
    {
        self.old_textures.push(copy.colors);
        self.old_textures.push(copy.normals);
    };
    self.meshes.clear();
    self.materials.clear();
    self.shaders.clear();
    self.textures.clear();
    self.drop_old();
}

<* @param [&in] self *>
fn bool Resources.has_copies(&self)
{
    return self.meshes.len() || self.materials.len() || self.shaders.len() || self.textures.len()
        || self.old_meshes.len() || self.old_shaders.len() || self.old_textures.len();
}

<*
 Takes out each copy whose asset is gone or has a new version. Call it before a scene, and `drop_old` after it.

 @param [&inout] self
*>
fn void Resources.refresh(&self) => @pool()
{
    foreach (id : self.meshes.tkeys())
    {
        graphics::MeshCopy copy = self.meshes.get(id) ?? {};
        if (copy.version == self.version_of((assets::Handle{assets::Model}){ id })) continue;
        self.old_meshes.push(copy.mesh);
        self.meshes.remove(id);
    }
    foreach (id : self.materials.tkeys())
    {
        graphics::Material material = self.materials.get(id) ?? {};
        if (material.version == self.version_of_material({ id })) continue;
        alloc::free(self.allocator, material.textures);
        self.materials.remove(id);
    }
    foreach (id : self.shaders.tkeys())
    {
        graphics::ShaderCopy copy = self.shaders.get(id) ?? {};
        if (copy.version == self.version_of((assets::Handle{assets::Shader}){ id })) continue;
        self.old_shaders.push(copy.shader);
        self.shaders.remove(id);
    }
    foreach (id : self.textures.tkeys())
    {
        graphics::TextureCopy copy = self.textures.get(id) ?? {};
        if (copy.version == self.version_of((assets::Handle{assets::Texture}){ id })) continue;
        self.old_textures.push(copy.colors);
        self.old_textures.push(copy.normals);
        self.textures.remove(id);
    }
}

<*
 Drops what `refresh` took out. Call it after `end_scene`, because the scene before could use it.

 @param [&inout] self
*>
fn void Resources.drop_old(&self)
{
    graphics::Renderer* renderer = self.renderer;
    foreach (mesh : self.old_meshes) if (mesh) renderer.api.drop_mesh(renderer, mesh);
    foreach (shader : self.old_shaders) if (shader) renderer.api.drop_shader(renderer, shader);
    foreach (texture : self.old_textures) if (texture) renderer.api.drop_texture(renderer, texture);
    self.old_meshes.clear();
    self.old_shaders.clear();
    self.old_textures.clear();
}

<*
 Gives the meshes of a model, and uploads them at the first use.

 @param [&inout] self
 @return "null if the asset is not there, or if the renderer cannot draw it; the log says why"
*>
fn graphics::Mesh Resources.mesh(&self, assets::Handle{assets::Model} handle)
{
    if (try known = self.meshes.get(handle.id)) return known.mesh;

    assets::Model*? model = assets::try_get(self.assets, handle);
    if (catch model) return {};
    graphics::MeshCopy copy = {
        .mesh = self.renderer.api.upload_mesh(self.renderer, model), .version = self.version_of(handle)
    };
    self.meshes.set(handle.id, copy);
    return copy.mesh;
}

<*
 Gives the material with its textures and its shader on the GPU.

 @param [&inout] self
 @return "`assets::DEFAULT_MATERIAL` if the asset is not there; the slices are valid until it changes or `refresh` runs"
*>
fn graphics::Material Resources.material(&self, assets::Handle{assets::Material} handle)
{
    if (try known = self.materials.get(handle.id)) return known;

    assets::Material*? asset = assets::try_get(self.assets, handle);
    if (catch asset)
    {
        const assets::Material PLAIN = assets::DEFAULT_MATERIAL;
        return { .color = PLAIN.color, .metallic = PLAIN.metallic, .roughness = PLAIN.roughness };
    }
    graphics::Material material = {
        .id = handle.id,
        .version = self.version_of_material(handle),
        .shader = self.shader(asset.shader),
        .color = asset.color,
        .color_map = self.texture(asset.color_map),
        .normal_map = self.texture(asset.normal_map, is_color: false),
        .metallic = asset.metallic,
        .roughness = asset.roughness,
    };
    // The shader of the renderer has other parameters than a shader that did not load.
    if (material.shader || !asset.shader.id)
    {
        material.values = asset.values;
        material.textures = alloc::new_array(self.allocator, graphics::ShaderTexture, asset.textures.len);
        foreach (i, picture : asset.textures)
        {
            bool is_color = picture.name != NORMAL_MAP;
            material.textures[i] = { .name = picture.name, .texture = self.texture(picture.texture, is_color) };
        }
    }
    self.materials.set(handle.id, material);
    return material;
}

<*
 Gives the texture that a camera draws into.

 @param [&inout] self
 @return "null if the asset is not there or is a picture; the log says why"
*>
fn graphics::Texture Resources.target(&self, assets::Handle{assets::Texture} handle)
{
    graphics::Texture texture = self.texture(handle);
    graphics::TextureCopy*? copy = self.textures.get_ref(handle.id);
    if (catch copy) return {};
    if (copy.is_target) return texture;
    if (!copy.is_refused)
    {
        self.renderer.log.error("A camera cannot draw into the asset %d, because it is a picture.", handle.id);
        copy.is_refused = true;
    }
    return {};
}

// --- Private API ---

module magic::graphics @private;
import magic;

// --- Constants and faults ---

<* The name of the texture of a shader that has directions and not colours. *>
const String NORMAL_MAP = "normal_map";

<*
 Gives the shader, or null for the one of the renderer.

 @param [&inout] self
*>
fn graphics::Shader Resources.shader(&self, assets::Handle{assets::Shader} handle)
{
    if (try known = self.shaders.get(handle.id)) return known.shader;

    assets::Shader*? shader = assets::try_get(self.assets, handle);
    if (catch shader) return {};
    graphics::ShaderCopy copy = {
        .shader = self.renderer.api.upload_shader(self.renderer, handle.id, shader),
        .version = self.version_of(handle),
    };
    self.shaders.set(handle.id, copy);
    return copy.shader;
}

<*
 Gives the texture, or null if the asset is not there.

 @param [&inout] self
*>
fn graphics::Texture Resources.texture(&self, assets::Handle{assets::Texture} handle, bool is_color = true)
{
    graphics::TextureCopy copy = self.textures.get(handle.id) ?? {};
    if (copy.is_target) return copy.colors;
    if (is_color ? copy.has_colors : copy.has_normals) return is_color ? copy.colors : copy.normals;

    assets::Texture*? texture = assets::try_get(self.assets, handle);
    if (catch texture) return {};
    copy.is_target = !texture.pixels.len;
    graphics::Texture uploaded = copy.is_target
        ? self.renderer.api.make_texture(self.renderer, texture.width, texture.height)
        : self.renderer.api.upload_texture(self.renderer, texture, is_color);
    copy.version = self.version_of(handle);
    if (is_color || copy.is_target)
    {
        copy.colors = uploaded;
        copy.has_colors = true;
    }
    else
    {
        copy.normals = uploaded;
        copy.has_normals = true;
    }
    self.textures.set(handle.id, copy);
    return uploaded;
}

<*
 Gives a hash of the versions of the material and of the assets that it uses. It changes when one of them goes or loads
 again. Gives 0 if the material is not there.

 @param [&inout] self
*>
fn ulong Resources.version_of_material(&self, assets::Handle{assets::Material} handle)
{
    assets::Material*? material = assets::try_get(self.assets, handle);
    if (catch material) return 0;
    // One at a time: two versions that go up together can have the same XOR as before.
    ulong version = add_version(0, self.version_of(handle));
    version = add_version(version, self.version_of(material.color_map));
    version = add_version(version, self.version_of(material.normal_map));
    version = add_version(version, self.version_of(material.shader));
    foreach (picture : material.textures) version = add_version(version, self.version_of(picture.texture));
    return version;
}

<* The step of the hash FNV-1a, with a version in place of a byte. *>
fn ulong add_version(ulong hash, ulong version) => (hash ^ version) * 0x100_0000_01b3;

<*
 Gives the version of the asset, or 0 if it is not there. This loads an asset again whose loader changed.

 @param [&inout] self
*>
macro ulong Resources.version_of(&self, handle) => assets::try_version(self.assets, handle) ?? 0;
