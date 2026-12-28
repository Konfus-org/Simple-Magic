<* Tests of the material: what a `.material` file sets, and what it can leave out. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Material} MATERIAL = { 8 };

// --- Public API ---

fn void a_material_has_the_fields_of_its_file() @test
{
    @with_material(`{ "color": [1, 0, 0, 1], "metallic": 1, "roughness": 0.5 }`; assets::Material* material)
    {
        test::eq(material.color, (float[<4>]){ 1, 0, 0, 1 });
        test::eq(material.metallic, 1.0f);
        test::eq(material.roughness, 0.5f);
    };
}

fn void a_field_that_the_file_leaves_out_has_its_default() @test
{
    @with_material(`{ "metallic": 1 }`; assets::Material* material)
    {
        test::eq(material.color, (float[<4>]){ 1, 1, 1, 1 });
        test::eq(material.roughness, 1.0f);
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
