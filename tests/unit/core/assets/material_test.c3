<* Tests of the material: what a `.material` file sets, and what it can leave out. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Material} MATERIAL = { 8 };

const assets::Handle{assets::Texture} TEXTURE = { 9 };

const assets::Handle{assets::Shader} SHADER = { 10 };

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

fn void a_material_has_the_values_of_its_shader() @test
{
    @with_material(`{ "values": { "speed": 2, "tint": [0, 0.5, 1, 4] } }`; assets::Material* material)
    {
        test::eq(material.values.len, 2);
        test::eq(material.values[0].name, "speed");
        test::eq(material.values[0].numbers[0], 2.0f);
        test::eq(material.values[1].numbers[2], 1.0f);
        test::eq(material.values[1].numbers[3], 4.0f);
    };
}

fn void a_value_with_more_than_four_numbers_does_not_load() @test
{
    FakeFile[*] files = {
        { "a.material", `{ "values": { "tint": [1, 2, 3, 4, 5] } }` },
        { "a.material.meta", `{ "id": 8, "type": "Material" }` },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        test::eq(@ok(assets::try_load(&app.assets, MATERIAL)), false);

        test::eq(machine.heard.count("BAD_SHADER_VALUE"), 1);
    };
}

fn void a_material_loads_and_unloads_its_shader_and_its_textures() @test
{
    FakeFile[*] files = {
        { "a.material", `{ "shader": 10, "textures": { "floor_map": 9 } }` },
        { "a.material.meta", `{ "id": 8, "type": "Material" }` },
        { "a.png", "pixels" },
        { "a.png.meta", TEXTURE_META },
        { "a.glsl", "code" },
        { "a.glsl.meta", `{ "id": 10, "type": "Shader" }` },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        assets::Registry* registry = &app.assets;
        registry.register_loader(assets::loader{assets::Texture}({ "png" }, &try_load_texture));
        registry.register_loader(assets::loader{assets::Shader}({ "glsl" }, &try_load_shader));

        test::eq(@ok(assets::try_load(registry, MATERIAL)), true);
        test::eq(@ok(assets::try_get(registry, TEXTURE)), true);
        test::eq(@ok(assets::try_get(registry, SHADER)), true);

        assets::unload(registry, MATERIAL);
        test::eq(@catch(assets::try_get(registry, TEXTURE)), assets::NOT_LOADED);
        test::eq(@catch(assets::try_get(registry, SHADER)), assets::NOT_LOADED);
    };
}

fn void a_material_loads_its_color_map_and_its_normal_map() @test
{
    @with_textured_material(TEXTURE_META; assets::Registry* registry)
    {
        assets::Material* material = assets::try_load(registry, MATERIAL) ?? null;

        test::ne(material, null);
        assets::Texture* texture = assets::try_get(registry, material.color_map) ?? null;
        test::ne(texture, null);
        test::eq(material.normal_map.id, TEXTURE.id);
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

fn void a_material_gets_a_texture_that_failed_after_its_file_is_right() @test
{
    @with_textured_material(`{ "id": 9, "type": "Texture" }`; assets::Registry* registry)
    {
        registry.register_loader(assets::loader{assets::Texture}({ "png" }, &try_load_no_texture));

        assets::Material* material = assets::try_load(registry, MATERIAL) ?? null;
        test::ne(material, null);
        test::eq(material.color_map.id, TEXTURE.id);
        test::eq(@catch(assets::try_get(registry, TEXTURE)), assets::NOT_LOADED);
        registry.register_loader(assets::loader{assets::Texture}({ "png" }, &try_load_texture));

        test::eq(@ok(assets::try_get(registry, material.color_map)), true);
        test::ne(assets::try_version(registry, material.color_map) ?? 0, 0UL);
    };
}

// --- Private API ---

<*
 @param [&in] source
 @param [&inout] texture
*>
fn void? try_load_no_texture(assets::Source* source, assets::Texture* texture) => NOT_FOUND~;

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

<* Runs the body with the file of a material that has `TEXTURE` as each of its maps, and a loader of textures. *>
macro @with_textured_material(String texture_meta; @body(assets::Registry* registry))
{
    FakeFile[*] files = {
        { "a.material", `{ "color_map": 9, "normal_map": 9 }` },
        { "a.material.meta", `{ "id": 8, "type": "Material" }` },
        { "a.png", "pixels" },
        { "a.png.meta", texture_meta },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        app.assets.register_loader(assets::loader{assets::Texture}({ "png" }, &try_load_texture));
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

<*
 @param [&in] source
 @param [&inout] shader
*>
fn void? try_load_shader(assets::Source* source, assets::Shader* shader) {}
