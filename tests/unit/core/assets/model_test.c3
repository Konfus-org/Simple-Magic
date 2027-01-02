<* Tests of the model: what a `.model` file must have. *>
module magic::tests::assets;
import magic;
import magic::assets @public;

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

fn void a_model_loads_from_the_bytes_that_write_gives() @test
{
    DString file;
    file.init(mem);
    defer file.free();
    triangle().save(&file);

    @with_model(file.str_view(); assets::Registry* registry)
    {
        assets::Model* model = assets::try_load(registry, MODEL)!!;

        test::eq(model.meshes.len, 2);
        test::eq(model.meshes[0].vertices.len, 0);
        test::eq(model.meshes[1].vertices.len, 3);
        test::eq(model.meshes[1].vertices[2].uv, (maths::Vector2){ 4, 5 });
        test::eq(model.meshes[1].indices[1], 2U);
        test::eq(model.meshes[1].material_slot, 7U);
    };
}

<* If a count came first to an allocation, it could want more memory than there is. *>
fn void bytes_that_stop_early_are_no_model() @test
{
    DString file;
    file.init(mem);
    defer file.free();
    triangle().save(&file);
    String whole = file.str_view();

    for (sz size; size < whole.len; size++)
    {
        @with_model(whole[:size]; assets::Registry* registry)
        {
            test::@error(assets::try_load(registry, MODEL), assets::NOT_LOADED);
        };
    }
}

<* A wrong number would want more memory than there is. *>
fn void bytes_with_a_number_that_is_too_large_are_no_model() @test
{
    DString file;
    file.init(mem);
    defer file.free();
    triangle().save(&file);
    sz count = assets::MODEL_MARK.len; // The number of the meshes, and then the ones of each mesh.

    foreach (at : (sz[3]){ count, count + 4, count + 8 })
    {
        String bytes = file.str_view().copy(mem);
        defer bytes.free(mem);
        bytes.ptr[at:4] = "\xff\xff\xff\xff"[..];
        @with_model(bytes; assets::Registry* registry)
        {
            test::@error(assets::try_load(registry, MODEL), assets::NOT_LOADED);
        };
    }
}

fn void bytes_with_an_index_past_the_vertices_are_no_model() @test
{
    uint[*] indices = { 0, 1, 3 };
    assets::Vertex[3] vertices;
    assets::Mesh[*] meshes = { { .vertices = &vertices, .indices = &indices } };
    DString file;
    file.init(mem);
    defer file.free();
    (assets::Model){ &meshes }.save(&file);

    @with_model(file.str_view(); assets::Registry* registry)
    {
        test::@error(assets::try_load(registry, MODEL), assets::NOT_LOADED);
    };
}

fn void unload_model_leaves_no_mesh() @test
{
    assets::Registry registry = { .allocator = mem };
    assets::Model model = { .meshes = alloc::new_array(mem, assets::Mesh, 1) };

    assets::unload_model(&registry, &model);

    test::eq(model.meshes.len, 0);
}

<* The test stops if memory stays. *>
fn void free_meshes_frees_what_each_mesh_owns() @test
{
    assets::Mesh[] meshes = alloc::new_array(mem, assets::Mesh, 2);
    meshes[1].vertices = alloc::new_array(mem, assets::Vertex, 3);
    meshes[1].indices = alloc::new_array(mem, uint, 3);

    assets::free_meshes(mem, meshes);
}

fn void each_serializer_of_a_model_can_save_it() @test
{
    test::ne(assets::model_serializer().save, null);
    test::eq(assets::texture_serializer().save, null); // It has no method `save`.
}

// --- Private API ---

<* Gives a model with an empty mesh and a triangle. *>
fn assets::Model triangle()
{
    static uint[3] indices = { 0, 2, 1 };
    static assets::Vertex[3] vertices = { [2] = { .uv = { 4, 5 } } };
    static assets::Mesh[2] meshes;
    meshes[1] = { .vertices = &vertices, .indices = &indices, .material_slot = 7 };
    return { &meshes };
}

<* Runs the body with the registry of an app that has one model. The app stops if the model does not free its memory. *>
macro @with_model(String text; @body(assets::Registry* registry))
{
    FakeFile[*] files = { { "a.model", text }, { "a.model.meta", `{ "id": 9 }` } };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        @body(&app.assets);
    };
}
