<* Tests of the baked form of a model, which a model gem bakes and each app loads. *>
module magic::tests::assets::baked_model;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Model} ROCK @private = { 1 };

const assets::Vertex[*] CORNERS @private = {
    { .position = { 1, 2, 3 }, .normal = { 0, 1, 0 }, .uv = { 0.5, 1 } },
    { .position = { 4, 5, 6 } },
    { .position = { 7, 8, 9 } },
    { .position = { 1, 0, 1 } },
};

const uint[6] FULL @private = { 0, 1, 2, 2, 1, 3 };

// --- Public API ---

fn void a_baked_model_has_the_meshes_of_its_file() @test
{
    @with_rock(; assets::Registry* registry)
    {
        assets::Model* rock = assets::try_load(registry, ROCK)!!;

        test::eq(rock.meshes.len, 2);
        test::eq(rock.meshes[0].vertices.len, CORNERS.len);
        test::eq(rock.meshes[0].vertices[0].position, (maths::Vector3){ 1, 2, 3 });
        test::eq(rock.meshes[0].vertices[0].normal, (maths::Vector3){ 0, 1, 0 });
        test::eq(rock.meshes[0].vertices[0].uv, (maths::Vector2){ 0.5, 1 });
        foreach (i, index : FULL) test::eq(rock.meshes[0].indices[i], index);
        test::eq(rock.meshes[1].material_slot, 7u);
        test::eq(rock.meshes[1].indices.len, 0);
    };
}

fn void bake_model_adds_the_levels_of_the_simplifier() @test
{
    @with_rock(; assets::Registry* registry)
    {
        assets::Model* rock = assets::try_load(registry, ROCK)!!;

        test::eq(rock.levels.len, 2);
        test::eq(rock.levels[0].size, 0.5f);
        test::eq(rock.levels[0].meshes[0].indices.len, 3);
        test::eq(rock.levels[0].meshes[0].material_slot, 7u);
        test::eq(rock.levels[1].size, 0.25f);
    };
}

fn void a_model_with_no_simplifier_has_no_level() @test
{
    @with_rock(; assets::Registry* registry)
    {
        registry.simplifier = null;

        test::eq(assets::try_load(registry, ROCK)!!.levels.len, 0);
    };
}

fn void bake_model_keeps_the_levels_of_the_file() @test => @pool()
{
    @with_rock(; assets::Registry* registry)
    {
        assets::Source source = { .registry = registry };
        assets::Mesh[1] meshes;
        assets::ModelLevel[1] levels = { { 0.125, &meshes } };

        source.data = assets::bake_model(&source, tmem, &&(assets::Model){ .levels = &levels });

        assets::Model model;
        assets::try_load_baked_model(&source, &model)!!;
        defer assets::unload_model(registry, &model);
        test::eq(model.levels.len, 1);
        test::eq(model.levels[0].size, 0.125f);
    };
}

<* The registry stops the app if a load that failed keeps memory. *>
fn void baked_data_that_stops_early_does_not_load() @test => @pool()
{
    @with_rock(; assets::Registry* registry)
    {
        assets::Source source = { .registry = registry };
        bake_rock(&source, tmem)!!;
        char[] whole = bake_rock(&source, tmem)!!;
        for (sz size; size < whole.len; size++)
        {
            source.data = whole[:size];
            assets::Model model;

            test::@error(assets::try_load_baked_model(&source, &model), assets::BAD_MESH);

            test::eq(model.meshes.len, 0);
        }
    };
}

<* If the count came first to an allocation, it would want more memory than there is. *>
fn void baked_data_with_a_count_that_is_too_large_does_not_load() @test
{
    @with_rock(; assets::Registry* registry)
    {
        char[4] count = { 0xFF, 0xFF, 0xFF, 0xFF };
        assets::Source source = { .registry = registry, .data = &count };
        assets::Model model;

        test::@error(assets::try_load_baked_model(&source, &model), assets::BAD_MESH);
    };
}

fn void a_baked_model_has_a_version() @test
{
    test::ne(assets::baked_model_version(), 0UL);
}

fn void a_baked_model_with_an_index_past_its_vertices_does_not_load() @test => @pool()
{
    @with_rock(; assets::Registry* registry)
    {
        assets::Source source = { .registry = registry };
        uint[3] indices = { 0, 1, 2 };
        assets::Mesh[1] meshes = { { .indices = &indices } };
        source.data = assets::bake_model(&source, tmem, &&(assets::Model){ .meshes = &meshes });
        assets::Model model;

        test::@error(assets::try_load_baked_model(&source, &model), assets::BAD_MESH);
    };
}

// --- Private API ---

<* Runs the body with the registry of an app that has one file, a rock, and a simplifier that gives two levels. *>
macro @with_rock(; @body(assets::Registry* registry))
{
    FakeFile[*] files = { { "a.rock", "stone" }, { "a.rock.meta", `{ "id": 1 }` } };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        app.simplifier.api.make_levels = &make_two;
        app.assets.register_loader(
            assets::loader{assets::Model}(
                { "rock" },
                &assets::try_load_baked_model,
                &assets::unload_model,
                &bake_rock
            )
        );
        @body(&app.assets);
    };
}

<* @param [&in] source *>
fn char[]? bake_rock(assets::Source* source, Allocator allocator)
{
    assets::Vertex[4] corners = CORNERS;
    uint[6] indices = FULL;
    assets::Mesh[2] meshes = { { .vertices = &corners, .indices = &indices }, { .material_slot = 7 } };
    return assets::bake_model(source, allocator, &&(assets::Model){ .meshes = &meshes });
}

<*
 @param [&in] simplifier
 @param [&in] model
*>
fn assets::ModelLevel[] make_two(assets::Simplifier* simplifier, Allocator allocator, assets::Model* model)
{
    assets::ModelLevel[] levels = alloc::new_array(allocator, assets::ModelLevel, 2);
    levels[0] = { .size = 0.5, .meshes = alloc::new_array(allocator, assets::Mesh, 1) };
    levels[0].meshes[0] = {
        .vertices = alloc::clone_slice(allocator, model.meshes[0].vertices),
        .indices = alloc::clone_slice(allocator, model.meshes[0].indices[:3]),
        .material_slot = 7,
    };
    levels[1] = { .size = 0.25 };
    return levels;
}
