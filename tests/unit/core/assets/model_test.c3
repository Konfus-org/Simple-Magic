<* Tests of the model: what a `.model` file must have. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Model} MODEL = { 9 };

const String VERTICES @private =
    `"vertices": [{ "position": [1, 2, 3] }, { "normal": [0, 1, 0] }, { "uv": [0, 1] }]`;

// --- Public API ---

fn void a_model_has_the_vertices_of_its_file() @test
{
    @with_model(`{ "meshes": [{ ` +++ VERTICES +++ `, "indices": [0, 1, 2] }] }`; assets::Registry* registry)
    {
        assets::Model* model = assets::try_load(registry, MODEL) ?? null;

        test::ne(model, null);
        test::eq(model.meshes[0].vertices[0].position, (maths::Vector3){ 1, 2, 3 });
        test::eq(model.meshes[0].indices[2], 2U);
    };
}

fn void a_model_with_an_index_past_its_vertices_does_not_load() @test
{
    @with_model(`{ "meshes": [{ ` +++ VERTICES +++ `, "indices": [0, 1, 3] }] }`; assets::Registry* registry)
    {
        assets::Model*? model = assets::try_load(registry, MODEL);

        test::eq(@catch(model), assets::NOT_LOADED);
    };
}

fn void a_model_with_part_of_a_triangle_does_not_load() @test
{
    @with_model(`{ "meshes": [{ ` +++ VERTICES +++ `, "indices": [0, 1] }] }`; assets::Registry* registry)
    {
        assets::Model*? model = assets::try_load(registry, MODEL);

        test::eq(@catch(model), assets::NOT_LOADED);
    };
}

fn void a_model_whose_levels_are_not_from_large_to_small_does_not_load() @test
{
    String[*] levels = {
        `[{ "size": 0.1 }, { "size": 0.3 }]`, `[{ "size": 0.1 }, { "size": 0.1 }]`, `[{ "size": 0 }]`
    };
    foreach (wrong : levels)
    {
        @with_model(string::tformat(`{ "levels": %s }`, wrong); assets::Registry* registry)
        {
            test::@error(assets::try_load(registry, MODEL), assets::NOT_LOADED);
        };
    }
}

fn void a_level_with_an_index_past_its_vertices_does_not_load() @test
{
    const String LEVEL = `{ "levels": [{ "size": 0.1, "meshes": [{ "indices": [0, 1, 2] }] }] }`;
    @with_model(LEVEL; assets::Registry* registry)
    {
        test::@error(assets::try_load(registry, MODEL), assets::NOT_LOADED);
    };
}

// --- Private API ---

<* Runs the body with the registry of an app that has one model. The app stops if the model does not free its memory. *>
macro @with_model(String text; @body(assets::Registry* registry))
{
    FakeFile[*] files = { { "a.model", text }, { "a.model.meta", `{ "id": 9, "type": "Model" }` } };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        @body(&app.assets);
    };
}
