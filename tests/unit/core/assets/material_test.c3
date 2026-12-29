<* Tests of the material: what a `.material` file sets, and what it can leave out. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Material} MATERIAL = { 8 };

const assets::Handle{assets::Texture} TEXTURE = { 9 };

const String TEXTURE_META = `{ "id": 9, "type": "Texture" }`;

// --- Public API ---

fn void a_material_has_the_fields_of_its_file() @test
{
    @with_material(`{ "color": [1, 0, 0, 1], "metallic": 1, "roughness": 0.5 }`; assets::Material* material)
    {
        test::eq(material.color, (maths::Vector4){ 1, 0, 0, 1 });
        test::eq(material.metallic, 1.0f);
        test::eq(material.roughness, 0.5f);
    };
}

fn void a_field_that_the_file_leaves_out_has_its_default() @test
{
    @with_material(`{ "metallic": 1 }`; assets::Material* material)
    {
        test::eq(material.color, (maths::Vector4){ 1, 1, 1, 1 });
        test::eq(material.roughness, 1.0f);
    };
}

fn void a_material_loads_its_color_map() @test
{
    @with_textured_material(TEXTURE_META; assets::Registry* registry)
    {
        assets::Material* material = assets::try_load(registry, MATERIAL) ?? null;

        test::ne(material, null);
        assets::Texture* texture = assets::try_get(registry, material.color_map) ?? null;
        test::ne(texture, null);
    };
}

fn void a_material_unloads_its_color_map() @test
{
    @with_textured_material(TEXTURE_META; assets::Registry* registry)
    {
        test::@check(@ok(assets::try_load(registry, MATERIAL)));

        assets::unload(registry, MATERIAL);

        test::eq(@catch(assets::try_get(registry, TEXTURE)), assets::NOT_LOADED);
    };
}

fn void a_material_with_no_color_map_to_load_does_not_load() @test
{
    @with_textured_material(`{ "id": 5, "type": "Texture" }`; assets::Registry* registry)
    {
        test::eq(@catch(assets::try_load(registry, MATERIAL)), assets::NOT_LOADED);
    };
}

// --- Private API ---

<* Runs the body with the material that the text of a file makes. *>
macro @with_material(String text; @body(assets::Material* material))
{
    FakeFile[*] files = { { "a.material", text }, { "a.material.meta", `{ "id": 8, "type": "Material" }` } };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        assets::Material* material = assets::try_load(&app.assets, MATERIAL) ?? null;
        test::ne(material, null);
        @body(material);
    };
}

<* Runs the body with the file of a material that has `TEXTURE` as its color map, and a loader of textures. *>
macro @with_textured_material(String texture_meta; @body(assets::Registry* registry))
{
    FakeFile[*] files = {
        { "a.material", `{ "color_map": 9 }` },
        { "a.material.meta", `{ "id": 8, "type": "Material" }` },
        { "a.png", "pixels" },
        { "a.png.meta", texture_meta },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        app.assets.register(assets::loader{assets::Texture}({ "png" }, &try_load_texture));
        @body(&app.assets);
    };
}

<*
 @param [&in] source
 @param [&inout] texture
*>
fn void? try_load_texture(assets::Source* source, assets::Texture* texture)
{
    texture.width = 1;
}
