<* The meshes and the materials as Filament needs them. *>
module filament @private;
import std::collections::list, std::collections::map, filament_c, magic;

// --- Types ---

<* What a `graphics::Mesh` of this gem points at. *>
struct Mesh
{
    filament::MeshPart[] parts; // Owned.
}

<* The triangles that one material covers. *>
struct MeshPart
{
    filament_c::Mesh buffers; // Null for a part that is not drawn. Owned.
    uint material_slot;
}

<*
 The materials of the scene, by the id of their asset. Filament draws with an object for each set of values, which is
 too slow to make for each draw.
*>
struct Materials
{
    Allocator allocator;
    debug::Log* log; // Not owned.
    filament_c::State state; // Not owned.
    HashMap{ulong, filament::MaterialObject} objects;
    List{filament_c::Material} old_objects; // The ones that a new version replaced in this scene. Owned.
    ulong scene; // The number of the scene.
}

struct MaterialObject
{
    filament_c::Material object; // Owned.
    ulong version; // Of the `graphics::Material`.
    ulong last_scene; // The last scene that drew with it.
}

// --- Private API ---

<*
 @param [&inout] self
 @param [&inout] log : "must stay in memory until `free`"
*>
fn void Materials.init(&self, Allocator allocator, debug::Log* log)
{
    *self = { .allocator = allocator, .log = log };
    self.objects.init(allocator);
    self.old_objects.init(allocator, 0);
}

<*
 @param [&inout] self
 @require !self.objects.len() : "Filament must be closed"
*>
fn void Materials.free(&self)
{
    self.objects.free();
    self.old_objects.free();
    *self = {};
}

<* @param [&inout] self *>
fn void Materials.start_scene(&self) => self.scene++;

<*
 Gives the object of a material, and makes it if its version is new.

 @param [&inout] self
 @param [&in] material
 @return "not owned, valid until `destroy_unused`"
*>
fn filament_c::Material Materials.get(&self, graphics::Material* material)
{
    filament::MaterialObject known = self.objects.get(material.id) ?? {};
    if (!known.object || known.version != material.version)
    {
        // The drawables of the last scene can use the old one.
        if (known.object) self.old_objects.push(known.object);
        known = { .object = self.create(material), .version = material.version };
    }
    known.last_scene = self.scene;
    self.objects.set(material.id, known);
    return known.object;
}

<*
 Destroys each object that this scene did not draw with. No drawable can use one now.

 @param [&inout] self
*>
fn void Materials.destroy_unused(&self) => @pool()
{
    foreach (old : self.old_objects) filament_c::destroy_material(self.state, old);
    self.old_objects.clear();
    foreach (id : self.objects.tkeys())
    {
        filament::MaterialObject known = self.objects.get(id) ?? {};
        if (known.last_scene == self.scene) continue;
        filament_c::destroy_material(self.state, known.object);
        self.objects.remove(id);
    }
}

<*
 @param [&inout] self
 @param [&in] material
*>
fn filament_c::Material Materials.create(&self, graphics::Material* material)
{
    filament_c::Material made = filament_c::create_material(
        self.state,
        (filament_c::Shader)material.shader,
        (float*)&material.color,
        material.metallic,
        material.roughness,
        (filament_c::Texture)material.color_map,
        material.is_placeholder
    );
    if (material.normal_map) // A shader does not need to have it.
    {
        filament_c::set_texture(self.state, made, "normal_map", (filament_c::Texture)material.normal_map);
    }
    foreach (value : material.values) @pool()
    {
        if (filament_c::set_value(made, value.name.zstr_tcopy(), value.numbers.ptr, (uint)value.numbers.len)) continue;
        self.log.warn(
            "The shader of the material %d has no parameter '%s' with %d number(s).",
            material.id,
            value.name,
            value.numbers.len
        );
    };
    foreach (picture : material.textures) @pool()
    {
        filament_c::Texture texture = (filament_c::Texture)picture.texture;
        if (filament_c::set_texture(self.state, made, picture.name.zstr_tcopy(), texture)) continue;
        self.log.warn("The shader of the material %d has no texture '%s'.", material.id, picture.name);
    };
    return made;
}
