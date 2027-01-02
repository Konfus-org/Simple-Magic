<* Tests of the choice of a level for the place of an entity. *>
module magic::tests::gems::lod;
import magic, magic::ecs::components, magic::tests::graphics @public, lod, lod::choice;

// --- Constants and faults ---

<*
 The camera of `add_camera` has the angle for which a level has its distance. The sphere around the model has a radius
 of the square root of 3.
*>
const String HOUSE_MODEL @private = `{
    "meshes": [{ "vertices": [{ "position": [-1, -1, -1] }, { "position": [1, 1, 1] }, { "position": [0, 0, 0] }] }]
}`;

const String HOUSE_META @private = `{
    "id": 1,
    "Lod": { "levels": [{ "distance": 10, "triangles": 0.5 }, { "distance": 30, "triangles": 0.1 }] }
}`;

const usz META_FILE @private = graphics::HOUSE_FILE + 1;

<* The model is 20 metres to the side of its entity. *>
const String ASIDE @private = `{
    "meshes": [{ "vertices": [{ "position": [19, -1, -1] }, { "position": [21, 1, 1] }] }]
}`;

<* The part of the triangles for which the bake of the tests gives an empty level. *>
const float NOT_WORTH_IT @private = 0.9;

// --- Public API ---

fn void an_entity_has_less_detail_at_a_larger_distance() @test
{
    float[*] distances = { 9.9, 10.1, 29.9, 30.1 };
    int[*] levels = { 0, 1, 1, 2 };
    foreach (i, distance : distances)
    {
        @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
        {
            ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
            graphics::add_camera(app, distance);

            chooser.update(&app.world);

            test::eq(level_of(app, house), levels[i]);
        };
    }
}

fn void an_entity_gets_more_detail_only_after_the_margin() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        ecs::Entity camera = graphics::add_camera(app, 11);
        chooser.update(&app.world);

        move(app, camera, 9.5);
        chooser.update(&app.world);
        test::eq(level_of(app, house), 1);

        move(app, camera, 9);
        chooser.update(&app.world);
        test::eq(level_of(app, house), 0);
    };
}

fn void the_nearest_camera_gives_the_detail() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        graphics::add_camera(app, 5);
        graphics::add_camera(app, 90);

        chooser.update(&app.world);

        test::eq(level_of(app, house), 0);
    };
}

fn void a_camera_that_does_not_see_the_layer_does_not_count() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        graphics::add_camera(app, 5, { .layers = 0b10 });
        graphics::add_camera(app, 15, { .layers = 0b01 });

        chooser.update(&app.world);

        test::eq(level_of(app, house), 1);
    };
}

fn void a_camera_with_a_small_area_needs_less_detail() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        graphics::add_camera(app, 7, { .area = { .width = 1, .height = 0.5 } });

        chooser.update(&app.world);

        test::eq(level_of(app, house), 1);
    };
}

fn void a_camera_in_the_model_sees_all_its_detail() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        graphics::add_camera(app, 0);

        chooser.update(&app.world);

        test::eq(level_of(app, house), 0);
    };
}

fn void a_larger_entity_keeps_its_detail_longer() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        components::Transform place = components::DEFAULT_TRANSFORM;
        place.scale = { 1, -2, 1 };
        app.world.set(house, place);
        graphics::add_camera(app, 19);

        chooser.update(&app.world);

        test::eq(level_of(app, house), 0);
    };
}

fn void the_distance_is_to_the_middle_of_the_model() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        graphics::change(app, machine, graphics::HOUSE_FILE, ASIDE);
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        components::Transform place = components::DEFAULT_TRANSFORM;
        place.rotation = maths::rotation(0, 180);
        place.scale = { 2, 2, 2 };
        app.world.set(house, place);
        graphics::add_camera(app, -45);

        chooser.update(&app.world);

        test::eq(level_of(app, house), 0);
    };
}

fn void each_model_has_its_own_levels() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        ecs::Entity tree = graphics::add_model(app, graphics::TREE, graphics::PLAIN);
        ecs::Entity second = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN, 50);
        ecs::Entity nothing = graphics::add_model(app, 0, graphics::PLAIN);
        graphics::add_camera(app, 15);

        chooser.update(&app.world);

        test::eq(level_of(app, house), 1);
        test::eq(level_of(app, tree), 0);
        test::eq(level_of(app, second), 2);
        test::eq(level_of(app, nothing), 0);
    };
}

fn void with_no_camera_an_entity_has_the_simplest_level() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);

        chooser.update(&app.world);

        test::eq(level_of(app, house), 2);
    };
}

fn void a_model_that_changed_is_measured_again() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        graphics::add_camera(app, 25);
        chooser.update(&app.world);
        test::eq(level_of(app, house), 1);

        graphics::change(app, machine, graphics::HOUSE_FILE, ASIDE);
        chooser.update(&app.world);

        test::eq(level_of(app, house), 0);
    };
}

fn void a_new_distance_in_the_meta_file_counts_at_once() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        graphics::add_camera(app, 15);
        chooser.update(&app.world);
        test::eq(level_of(app, house), 1);

        graphics::change(
            app, machine, META_FILE, `{ "id": 1, "Lod": { "levels": [{ "distance": 20, "triangles": 0.5 }] } }`
        );
        chooser.update(&app.world);

        test::eq(level_of(app, house), 0);
    };
}

fn void a_model_that_lost_its_trait_has_its_full_form() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        chooser.update(&app.world);

        graphics::change(app, machine, META_FILE, `{ "id": 1 }`);
        chooser.update(&app.world);

        test::eq(level_of(app, house), 0);
        test::eq(machine.heard.count("did not load"), 0);
    };
}

fn void a_trait_with_no_levels_gets_the_ones_for_the_size_of_the_model() @test
{
    float[*] distances = { 7.4, 7.6, 15.1, 30.1 };
    foreach (i, distance : distances)
    {
        @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
        {
            graphics::change(app, machine, META_FILE, `{ "id": 1, "Lod": {} }`);
            ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
            graphics::add_camera(app, distance);

            chooser.update(&app.world);

            test::eq(level_of(app, house), (int)i);
        };
    }
}

fn void an_empty_level_is_not_chosen() @test
{
    const String META = `{
        "id": 1,
        "Lod": {
            "levels": [
                { "distance": 10, "triangles": 0.9 },
                { "distance": 20, "triangles": 0.5 },
                { "distance": 30, "triangles": 0.9 }
            ]
        }
    }`;
    float[*] distances = { 15, 25, 35 };
    int[*] levels = { 0, 2, 2 };
    foreach (i, distance : distances)
    {
        @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
        {
            graphics::change(app, machine, META_FILE, META);
            ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
            graphics::add_camera(app, distance);

            chooser.update(&app.world);

            test::eq(level_of(app, house), levels[i]);
        };
    }
}

fn void a_model_that_the_game_changes_gets_its_own_level() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        ecs::Entity tree = graphics::add_model(app, graphics::TREE, graphics::PLAIN);
        graphics::add_camera(app, 15);
        chooser.update(&app.world);

        app.world.get(tree, components::Renderer).model = { graphics::HOUSE };
        chooser.update(&app.world);

        test::eq(level_of(app, tree), 1);
    };
}

fn void a_level_loads_one_time() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        chooser.update(&app.world);
        assets::Handle{assets::Model} level = app.world.get(house, components::Renderer).model;
        ulong version = assets::try_version(&app.assets, level)!!;

        chooser.update(&app.world);

        test::eq(assets::try_version(&app.assets, level)!!, version);
    };
}

fn void the_levels_unload_with_the_model() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        chooser.update(&app.world);
        assets::Handle{assets::Model} level = app.world.get(house, components::Renderer).model;
        assets::try_get(&app.assets, level)!!;

        assets::unload(&app.assets, (assets::Handle{assets::Model}){ graphics::HOUSE });
        chooser.update(&app.world);

        test::@error(assets::try_get(&app.assets, level), assets::NOT_LOADED);
        test::eq(level_of(app, house), 0);
    };
}

fn void clear_gives_each_entity_its_full_model() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity first = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        ecs::Entity second = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        chooser.update(&app.world);

        assets::Handle{assets::Model} level = app.world.get(first, components::Renderer).model;

        chooser.clear(&app.world);

        test::eq(level_of(app, first) + level_of(app, second), 0);
        test::@error(assets::try_get(&app.assets, level), assets::NOT_LOADED);
    };
}

fn void levels_that_are_not_from_near_to_far_are_wrong() @test
{
    lod::Level[*] wrong = { { 0, 0.5 }, { -1, 0.5 }, { 10, 0 }, { 10, 1 }, { float::nan, 0.5 }, { 5, 0.5 } };
    foreach (level : wrong)
    {
        lod::Level[*] levels = { { 5, 0.5 }, level };
        test::@error((lod::Lod){ .levels = &levels }.try_check(), lod::BAD_LEVELS);
    }
    lod::Level[*] right = { { 5, 0.5 }, { 6, 0.9 } };
    (lod::Lod){ .levels = &right }.try_check()!!;
    (lod::Lod){}.try_check()!!;
}

fn void the_ball_of_a_model_is_around_the_box_of_all_its_meshes() @test
{
    assets::Vertex[*] first = { { .position = { 1, 0, 0 } } };
    assets::Vertex[*] second = { { .position = { 1, 6, 8 } } };
    assets::Mesh[*] meshes = { { .vertices = &first }, { .vertices = &second }, {} };

    choice::Ball ball = choice::ball_around(&&(assets::Model){ .meshes = &meshes });

    test::eq(ball.middle, (maths::Vector3){ 1, 3, 4 });
    test::eq(ball.radius, 5f);
    test::eq(choice::ball_around(&&(assets::Model){}).radius, 0f);
}

fn void a_trait_chooses_its_levels_before_the_gem() @test => @pool()
{
    lod::Level[*] own = { { 5, 0.5 } };

    test::eq(choice::levels_for(tmem, &&(lod::Lod){ .levels = &own }, 2).len, 1);
    lod::Level[] levels = choice::levels_for(tmem, &&(lod::Lod){}, 2);

    test::eq(levels.len, choice::DEFAULTS.len);
    foreach (i, level : levels)
    {
        test::eq(level.triangles, choice::DEFAULTS[i].triangles);
        test::eq_approx(choice::distance_of(2, level.distance), choice::DEFAULTS[i].size, 4);
    }
}

// --- Private API ---

<* Runs the body with the house as a model with two levels, and with a new chooser. *>
macro @with_chooser(; @body(app::Application* app, Machine* machine, choice::Chooser* chooser))
{
    graphics::@with_scene(; app::Application* app, Machine* machine)
    {
        app.assets.register_loader(assets::baked_loader{assets::Model}({ "model" }, &try_read_model));
        app.assets.register_trait(assets::trait_type{lod::Lod}());
        app.assets.register_bake_step(assets::bake_step{assets::Model}(&try_make_levels));
        graphics::change(app, machine, graphics::HOUSE_FILE, HOUSE_MODEL);
        graphics::change(app, machine, META_FILE, HOUSE_META);
        choice::Chooser chooser;
        chooser.init(mem);
        defer
        {
            chooser.clear(&app.world);
            chooser.free();
        }
        @body(app, machine, &chooser);
    };
}

<*
 @param [&in] source
 @param [&inout] model
*>
fn void? try_read_model(assets::Source* source, assets::Model* model)
{
    assets::try_read_json{assets::Model}(source.registry.allocator, (String)source.data, model)!;
}

<*
 Gives each level one empty mesh.

 @param [&in] source
 @param [&in] model
*>
fn assets::Model[]? try_make_levels(assets::Source* source, assets::Model* model) => @pool()
{
    assets::Handle{assets::Model} handle = { source.id };
    lod::Lod*? trait = assets::try_get_trait{lod::Lod}(source.registry, handle);
    if (catch trait) return {};
    Allocator allocator = source.registry.allocator;
    lod::Level[] levels = choice::levels_for(tmem, trait, 1);
    assets::Model[] made = alloc::new_array(allocator, assets::Model, levels.len);
    foreach (i, level : levels)
    {
        if (level.triangles != NOT_WORTH_IT) made[i].meshes = alloc::new_array(allocator, assets::Mesh, 1);
    }
    return made;
}

<*
 @param [&inout] app
 @param x : "the new place"
*>
fn void move(app::Application* app, ecs::Entity camera, float x)
{
    app.world.get(camera, components::Transform).position.x = x;
}

<*
 Gives the number of the part that the entity shows, or -1 for a different model.

 @param [&inout] app
*>
fn int level_of(app::Application* app, ecs::Entity entity)
{
    assets::Handle{assets::Model} shown = app.world.get(entity, components::Renderer).model;
    assets::Handle{assets::Model} full = assets::whole(&app.assets, shown);
    for (uint i; i <= 3; i++) if (assets::part(&app.assets, full, i).id == shown.id) return (int)i;
    return -1;
}
