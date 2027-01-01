<* Tests of the renderer of the core: what it tells the `Api` to draw for a world. *>
module magic::tests::graphics;
import magic, magic::ecs::components, magic::tests::ecs::domains;

// --- Constants and faults ---

const String WITH_LEVELS @private = `{ "levels": [{ "size": 0.3 }, { "size": 0.1 }] }`;

// --- Public API ---

fn void a_frame_calls_the_api_in_its_order() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN);
        ecs::Entity camera = app.world.create();
        app.world.set(camera, (components::Transform){ .position = { 9, 0, 0 } });
        app.world.set(camera, components::DEFAULT_CAMERA);
        sz start = machine.calls.len();

        test::eq(draw(app), true);

        const String[*] CALLS = {
            "begin_frame",
            "begin_scene",
            "add_sun 100000",
            "upload mesh",
            "draw 1 with 3, 1 times",
            "end_scene",
            "begin_view at 9 in 0",
            "end_view",
            "present",
        };
        test::eq(machine.calls.len(), start + CALLS.len);
        foreach (i, call : CALLS) test::eq(machine.calls.at(start + i), call);
    };
}

fn void a_skipped_frame_draws_nothing() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN);
        machine.skips_frames = true;

        test::eq(draw(app), false);

        test::eq(machine.calls.count("begin_scene") + machine.calls.count("present"), 0);
    };
}

fn void a_world_with_no_camera_shows_a_frame_with_no_view() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        draw(app);

        test::eq(machine.calls.count("begin_view"), 0);
        test::eq(machine.calls.count("present"), 1);
    };
}

fn void the_view_is_what_the_camera_sees() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        ecs::Entity camera = app.world.create();
        app.world.set(camera, (components::Transform){ .rotation = { 1, 2, 3, 4 } });
        app.world.set(camera, (components::Camera){ .field_of_view = 60, .near = 2, .far = 30 });

        draw(app);

        test::eq(machine.view.rotation.k, 3.0f);
        test::eq(machine.view.field_of_view, 60.0f);
        test::eq(machine.view.near, 2.0f);
        test::eq(machine.view.far, 30.0f);
        test::eq(machine.view.area.x + machine.view.area.y, 0.0f);
        test::eq(machine.view.area.width, 1.0f);
        test::eq(machine.view.area.height, 1.0f);
        test::eq(machine.view.layers, components::ALL_LAYERS);
    };
}

fn void each_camera_gets_its_view() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_camera(app, 1, { .order = 2, .layers = 5, .area = { 0.5, 0, 0.5, 1 } });
        add_camera(app, 2, { .order = 1 });

        draw(app);

        test::eq(machine.calls.count("begin_scene"), 1);
        test::eq(place_of(machine, "begin_view at 1 in 0") > place_of(machine, "begin_view at 2 in 0"), true);
        test::eq(machine.calls.count("end_view"), 2);
        test::eq(machine.view.layers, (char)5);
        test::eq(machine.view.area.x, 0.5f);
    };
}

fn void a_camera_with_a_target_draws_into_its_texture() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_camera(app, 1);
        add_camera(app, 2, { .target = { SCREEN } });

        draw(app);
        draw(app);

        test::eq(machine.calls.count("make_texture 4 x 2"), 1);
        test::eq(machine.calls.count("begin_view at 2 in 1"), 2);
        test::eq(machine.calls.count("begin_view at 1 in 0"), 2);
    };
}

fn void a_camera_whose_texture_is_not_there_draws_nothing() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_camera(app, 2, { .target = { 99 } });
        add_camera(app, 3);

        draw(app);

        test::eq(machine.calls.count("begin_view at 2"), 0);
        test::eq(machine.calls.count("begin_view at 3 in 0"), 1);
    };
}

fn void a_target_that_the_renderer_cannot_have_gets_no_view() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.has_no_uploads = true;
        add_camera(app, 2, { .target = { SCREEN } });

        draw(app);
        draw(app);

        test::eq(machine.calls.count("make_texture"), 1);
        test::eq(machine.calls.count("begin_view"), 0);
        test::eq(machine.heard.count("is a picture"), 0);
    };
}

fn void a_camera_does_not_draw_into_a_picture() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_camera(app, 2, { .target = { PICTURE } });

        draw(app);
        draw(app);

        test::eq(machine.calls.count("begin_view"), 0);
        test::eq(machine.heard.count("A camera cannot draw into the asset 5, because it is a picture."), 1);
    };
}

fn void entities_in_two_layers_get_two_draws() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN);
        ecs::Entity hidden = add_model(app, HOUSE, PLAIN);
        components::Renderer look = { .model = { HOUSE }, .layer = 3 };
        look.materials[0] = { PLAIN };
        app.world.set(hidden, look);

        draw(app);

        test::eq(machine.calls.count("draw 1 with 3, 1 times"), 2);
        test::eq(machine.layer, (char)3);
    };
}

fn void a_model_is_drawn_at_its_place() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN, 12);

        draw(app);

        test::eq(machine.drawn[0].position.x, 12.0f);
    };
}

fn void one_call_draws_all_entities_that_look_the_same() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, TREE, PLAIN, 1);
        add_model(app, HOUSE, PLAIN);
        add_model(app, TREE, PLAIN, 2);
        add_model(app, TREE, BRICK, 3);

        draw(app);

        test::eq(machine.calls.count("draw "), 3);
        test::eq(machine.calls.count("with 3, 2 times"), 1);
        test::eq(machine.calls.count("with 4, 1 times"), 1);
    };
}

fn void each_frame_draws_the_entities_of_that_frame() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, TREE, PLAIN);
        ecs::Entity gone = add_model(app, TREE, PLAIN);
        draw(app);
        app.world.delete(gone);

        draw(app);

        test::eq(machine.calls.count("draw 1 with 3, 2 times"), 1);
        test::eq(machine.calls.count("draw 1 with 3, 1 times"), 1);
    };
}

fn void a_look_that_no_entity_has_is_forgotten() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        ecs::Entity gone = add_model(app, TREE, PLAIN);
        draw(app);
        app.world.delete(gone);

        draw(app);

        test::eq(machine.calls.count("draw "), 1);
        test::eq(app.renderer.groups.len(), 0);
    };
}

fn void the_draws_with_one_shader_come_one_after_the_other() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, TREE, PLAIN);
        add_model(app, TREE, WAVE);
        add_model(app, HOUSE, PLAIN);
        add_model(app, HOUSE, WAVE);

        draw(app);

        sz first;
        foreach (i, call : machine.calls.messages)
        {
            if (!call.starts_with("draw ")) continue;
            first = i;
            break;
        }
        test::eq(machine.calls.at(first).contains("with 3"), true);
        test::eq(machine.calls.at(first + 1).contains("with 3"), true);
        test::eq(machine.calls.at(first + 2).contains("with 6"), true);
        test::eq(machine.calls.at(first + 3).contains("with 6"), true);
    };
}

fn void draws_with_one_shader_keep_their_order() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        // The hash of the looks gives these a different order.
        for (ulong i = 0; i < 9; i++)
        {
            ecs::Entity entity = add_model(app, HOUSE, PLAIN, (float)(i + 1));
            components::Renderer look = { .model = { HOUSE } };
            look.materials[0] = { 100 + i }; // Not there.
            app.world.set(entity, look);
        }

        draw(app);

        float last;
        foreach (transform : machine.drawn[:9])
        {
            test::eq(transform.position.x, last + 1);
            last = transform.position.x;
        }
    };
}

fn void a_model_that_the_renderer_cannot_draw_gets_no_draw() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.has_no_uploads = true;
        add_model(app, HOUSE, PLAIN);

        draw(app);
        draw(app);

        test::eq(machine.calls.count("draw "), 0);
        test::eq(machine.calls.count("upload mesh"), 2); // The model, and the cube in its place.
    };
}

fn void a_model_with_no_mesh_is_forgotten_with_its_entity() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.has_no_uploads = true;
        ecs::Entity gone = add_model(app, HOUSE, PLAIN);
        draw(app);
        app.world.delete(gone);

        draw(app);

        test::eq(app.renderer.groups.len(), 0);
    };
}

fn void a_slot_with_no_material_gets_the_default_one() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, BRICK);

        draw(app);

        test::eq(machine.materials[0].id, BRICK);
        test::eq(machine.materials[1].id, 0UL);
        test::eq(machine.materials[1].roughness, 1.0f);
        test::eq(machine.materials[^1].color.x, 1.0f);
    };
}

fn void each_light_gives_what_its_kind_uses() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_light(app, { .kind = SUN, .intensity = 7 });
        add_light(app, { .kind = POINT, .intensity = 8, .range = 3 }, 1);
        add_light(app, { .kind = SPOT, .intensity = 9, .range = 4, .angle = 30 }, 2);

        draw(app);

        test::eq(machine.calls.count("add_sun 7"), 1);
        test::eq(machine.calls.count("add_point_light 8 at 1 to 3"), 1);
        test::eq(machine.calls.count("add_spot_light 9 at 2 to 4 of 30"), 1);
        test::eq(machine.calls.count("add_"), 3);
    };
}

fn void a_light_shines_where_its_entity_points() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        ecs::Entity sun = app.world.create();
        app.world.set(sun, (components::Transform){ .rotation = { 1, 2, 3, 4 } });
        app.world.set(sun, (components::Light){ .kind = SUN, .intensity = 7 });
        ecs::Entity spot = app.world.create();
        app.world.set(spot, (components::Transform){ .rotation = { 5, 6, 7, 8 } });
        app.world.set(spot, (components::Light){ .kind = SPOT, .intensity = 9 });

        draw(app);

        test::eq(machine.sun_rotation.k, 3.0f);
        test::eq(machine.spot_rotation.k, 7.0f);
    };
}

fn void a_second_sun_that_comes_back_gives_a_new_warning() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_light(app, { .kind = SUN, .intensity = 7 });
        ecs::Entity second = app.world.create();
        app.world.set(second, components::DEFAULT_TRANSFORM);
        app.world.set(second, (components::Light){ .kind = SUN, .intensity = 8 });
        draw(app);
        app.world.set(second, (components::Light){ .kind = SUN });
        draw(app);
        app.world.set(second, (components::Light){ .kind = SUN, .intensity = 8 });

        draw(app);

        test::eq(machine.heard.count("The world has 2 suns"), 2);
    };
}

fn void a_second_sun_gives_one_warning() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_light(app, { .kind = SUN, .intensity = 7 });
        add_light(app, { .kind = SUN, .intensity = 8 });

        draw(app);
        draw(app);

        test::eq(machine.calls.count("add_sun 7"), 2);
        test::eq(machine.calls.count("add_sun 8"), 0);
        test::eq(machine.heard.count("The world has 2 suns"), 1);
    };
}

fn void a_sun_that_comes_later_gives_the_warning_too() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_light(app, { .kind = SUN, .intensity = 7 });
        draw(app);
        add_light(app, { .kind = SUN, .intensity = 8 });

        draw(app);

        test::eq(machine.heard.count("The world has 2 suns"), 1);
    };
}

fn void a_sun_that_is_off_leaves_the_place_to_the_next_one() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_light(app, { .kind = SUN });
        add_light(app, { .kind = SUN, .intensity = 8 });

        draw(app);

        test::eq(machine.calls.count("add_sun 8"), 1);
        test::eq(machine.heard.count("suns"), 0);
    };
}

fn void a_world_with_its_sun_off_is_dark() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_light(app, { .kind = SUN });

        draw(app);

        test::eq(machine.calls.count("add_sun"), 0);
    };
}

fn void close_drops_each_upload_before_the_shutdown() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, WAVE);
        draw(app);

        app.renderer.close();

        test::eq(machine.calls.count("upload "), 4);
        test::eq(machine.calls.count("drop_"), 4);
        test::eq(machine.calls.at(machine.calls.len() - 1), "shutdown");
    };
}

fn void each_level_of_a_model_gets_its_own_draw() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        char[*] levels = { 0, 2, 2, 1 };
        foreach (level : levels) set_level(app, add_model(app, HOUSE, PLAIN), level);

        draw(app);

        test::eq(machine.calls.count("draw 1 with 3, 1 times"), 1);
        test::eq(machine.calls.count("draw 2 with 3, 1 times"), 1);
        test::eq(machine.calls.count("draw 3 with 3, 2 times"), 1);
    };
}

fn void a_level_that_the_model_does_not_have_shows_its_simplest_one() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        change(app, machine, HOUSE_FILE, WITH_LEVELS);
        set_level(app, add_model(app, HOUSE, PLAIN), 9);
        draw(app);
        test::eq(machine.calls.count("draw 3 with 3, 1 times"), 1); // The last one of the house.

        set_level(app, add_model(app, TREE, PLAIN), 9);
        draw(app);
        test::eq(machine.calls.count("draw 4 with 3, 1 times"), 1); // The tree, which has no level.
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
        test::eq(machine.calls.count("draw 4 with 3, 1 times"), 1);
    };
}

// --- Private API ---

<* @param [&inout] app *>
fn void set_level(app::Application* app, ecs::Entity entity, char level)
{
    app.world.get(entity, components::Renderer).level = level;
}
