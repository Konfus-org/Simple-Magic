<* Tests of the choice of a level for the place of an entity. *>
module magic::tests::gems::lod;
import magic, magic::ecs::components, magic::tests::graphics @public, lod::choice;

// --- Constants and faults ---

<*
 The sphere around the model has a radius of the square root of 3. With the angle of `add_camera`, the size is thus 3
 divided by the distance: the first level begins at 10 metres, and the second one at 30.
*>
const String WITH_LEVELS @private = `{
    "meshes": [{ "vertices": [{ "position": [-1, -1, -1] }, { "position": [1, 1, 1] }, { "position": [0, 0, 0] }] }],
    "levels": [{ "size": 0.3 }, { "size": 0.1 }]
}`;

<* The model is 20 metres to the side of its entity. *>
const String ASIDE @private = `{
    "meshes": [{ "vertices": [{ "position": [19, -1, -1] }, { "position": [21, 1, 1] }] }],
    "levels": [{ "size": 0.3 }]
}`;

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

fn void a_model_that_lost_its_levels_has_its_full_form() @test
{
    @with_chooser(; app::Application* app, Machine* machine, choice::Chooser* chooser)
    {
        ecs::Entity house = graphics::add_model(app, graphics::HOUSE, graphics::PLAIN);
        chooser.update(&app.world);

        graphics::change(app, machine, graphics::HOUSE_FILE, "{}");
        chooser.update(&app.world);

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

        choice::clear(&app.world);

        test::eq(level_of(app, first) + level_of(app, second), 0);
    };
}

// --- Private API ---

<* Runs the body with the house as a model with two levels, and with a new chooser. *>
macro @with_chooser(; @body(app::Application* app, Machine* machine, choice::Chooser* chooser))
{
    graphics::@with_scene(; app::Application* app, Machine* machine)
    {
        graphics::change(app, machine, graphics::HOUSE_FILE, WITH_LEVELS);
        choice::Chooser chooser;
        chooser.init(mem);
        defer chooser.free();
        @body(app, machine, &chooser);
    };
}

<*
 @param [&inout] app
 @param x : "the new place"
*>
fn void move(app::Application* app, ecs::Entity camera, float x)
{
    app.world.get(camera, components::Transform).position.x = x;
}

<* @param [&inout] app *>
fn int level_of(app::Application* app, ecs::Entity entity) => app.world.get(entity, components::Renderer).level;
