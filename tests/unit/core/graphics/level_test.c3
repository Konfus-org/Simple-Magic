<* Tests of the levels of a model: which one the renderer draws for the place of an entity. *>
module magic::tests::graphics;
import magic, magic::ecs::components, magic::tests::ecs::domains;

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
    int[*] meshes = { 1, 2, 2, 3 };
    foreach (i, distance : distances)
    {
        @with_scene(; app::Application* app, Machine* machine)
        {
            change(app, machine, HOUSE_FILE, WITH_LEVELS);
            add_model(app, HOUSE, PLAIN);
            add_camera(app, distance);

            draw(app);

            test::eq(drawn_mesh(machine), meshes[i]);
        };
    }
}

fn void an_entity_gets_more_detail_only_after_the_margin() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        ecs::Entity camera = add_camera(app, 11);
        draw(app);

        move(app, camera, 9.5);
        draw(app);
        test::eq(drawn_mesh(machine), 2);

        move(app, camera, 9);
        draw(app);
        test::eq(drawn_mesh(machine), 1);
    };
}

fn void the_nearest_camera_gives_the_detail() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        add_camera(app, 5);
        add_camera(app, 90);

        draw(app);

        test::eq(drawn_mesh(machine), 1);
    };
}

fn void a_camera_that_does_not_see_the_layer_does_not_count() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        add_camera(app, 5, { .layers = 0b10 });
        add_camera(app, 15, { .layers = 0b01 });

        draw(app);

        test::eq(drawn_mesh(machine), 2);
    };
}

fn void a_camera_with_a_small_area_needs_less_detail() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        add_camera(app, 7, { .area = { .width = 1, .height = 0.5 } });

        draw(app);

        test::eq(drawn_mesh(machine), 2);
    };
}

fn void a_camera_in_the_model_sees_all_its_detail() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        add_camera(app, 0);

        draw(app);

        test::eq(drawn_mesh(machine), 1);
    };
}

fn void a_larger_entity_keeps_its_detail_longer() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        ecs::Entity house = add_model(app, HOUSE, PLAIN);
        components::Transform place = components::DEFAULT_TRANSFORM;
        place.scale = { 1, -2, 1 };
        app.world.set(house, place);
        add_camera(app, 19);

        draw(app);

        test::eq(drawn_mesh(machine), 1);
    };
}

fn void the_distance_is_to_the_middle_of_the_model() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, ASIDE);
        ecs::Entity house = add_model(app, HOUSE, PLAIN);
        components::Transform place = components::DEFAULT_TRANSFORM;
        place.rotation = maths::rotation(0, 180);
        app.world.set(house, place);
        add_camera(app, -25);

        draw(app);

        test::eq(drawn_mesh(machine), 1);
    };
}

fn void two_entities_with_different_levels_get_two_draws() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        add_model(app, HOUSE, PLAIN, 50);
        add_model(app, HOUSE, PLAIN, 51);
        add_camera(app, 1);

        draw(app);

        test::eq(machine.calls.count("draw 1 with 3, 1 times"), 1);
        test::eq(machine.calls.count("draw 3 with 3, 2 times"), 1);
    };
}

fn void each_model_has_its_own_levels() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        add_model(app, TREE, PLAIN);
        add_camera(app, 15);

        draw(app);

        test::eq(machine.calls.count("draw 2 with"), 1); // The first level of the house.
        test::eq(machine.calls.count("draw 4 with"), 1); // The tree, which has no level.
    };
}

fn void the_level_of_an_entity_that_is_gone_is_forgotten() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        ecs::Entity gone = add_model(app, HOUSE, PLAIN);
        add_model(app, HOUSE, PLAIN);
        draw(app);
        app.world.delete(gone);

        draw(app);

        test::eq(app.renderer.last_levels.len(), 1);
    };
}

fn void a_model_that_changed_drops_each_of_its_levels() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        add_model(app, HOUSE, PLAIN);
        draw(app);
        change(app, machine, HOUSE_FILE, "{}");

        draw(app);

        String[*] drops = { "drop_mesh 1", "drop_mesh 2", "drop_mesh 3" };
        foreach (drop : drops) test::eq(machine.calls.count(drop), 1);
        test::eq(drawn_mesh(machine), 4);
    };
}

// --- Private API ---

<*
 @param [&inout] app
 @param x : "the new place"
*>
fn void move(app::Application* app, ecs::Entity camera, float x)
{
    components::Transform place = components::DEFAULT_TRANSFORM;
    place.position.x = x;
    app.world.set(camera, place);
}

<*
 Gives the number of the mesh of the last draw.

 @param [&in] machine
*>
fn int drawn_mesh(Machine* machine)
{
    foreach_r (call : machine.calls.messages)
    {
        if (call.starts_with("draw ")) return call[5:1].to_int()!!;
    }
    return 0;
}
