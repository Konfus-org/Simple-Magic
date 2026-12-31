<* Tests of the registry of what the GPU has: when an asset is uploaded and when it is dropped. *>
module magic::tests::graphics;
import magic, magic::ecs::components, magic::tests::ecs::domains;

// --- Public API ---

fn void an_asset_is_uploaded_one_time() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, WAVE);

        draw(app);
        draw(app);

        test::eq(machine.calls.count("upload mesh"), 1);
        test::eq(machine.calls.count("upload shader"), 1);
        test::eq(machine.calls.count("upload colors"), 1);
        test::eq(machine.calls.count("upload normals"), 1);
        test::eq(machine.calls.count("drop_"), 0);
    };
}

fn void a_new_version_of_a_model_is_uploaded_again() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN);
        draw(app);
        change(app, machine, HOUSE_FILE, "{ }");

        draw(app);

        test::eq(machine.calls.count("drop_mesh 1"), 1);
        test::eq(machine.calls.count("draw 2 with 3, 1 times"), 1);
    };
}

fn void a_new_version_of_a_shader_is_uploaded_again() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, WAVE);
        draw(app);
        graphics::Shader old = machine.materials[0].shader;
        change(app, machine, PROGRAM_FILE, "new code");

        draw(app);

        test::eq(machine.calls.count("upload shader"), 2);
        test::eq(machine.calls.count("drop_shader"), 1);
        test::eq(machine.materials[0].shader != old, true);
    };
}

fn void a_material_shows_what_a_camera_draws() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_camera(app, 2, { .target = { SCREEN } });
        add_model(app, HOUSE, MONITOR);

        draw(app);

        test::eq(machine.calls.count("make_texture"), 1);
        test::eq((uptr)machine.materials[0].color_map == 2, true);
        test::eq((uptr)machine.materials[0].normal_map == 2, true);
        test::eq(machine.calls.count("begin_view at 2 in 2"), 1);
    };
}

fn void a_target_with_a_new_size_is_made_again() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_camera(app, 2, { .target = { SCREEN } });
        draw(app);
        change(app, machine, SCREEN_FILE, `{ "width": 8, "height": 8 }`);

        draw(app);

        test::eq(machine.calls.count("make_texture 8 x 8"), 1);
        test::eq(machine.calls.count("drop_texture 1"), 1);
        test::eq(machine.calls.count("begin_view at 2 in 2"), 1);
    };
}

fn void two_materials_share_their_shader_and_their_textures() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, WAVE);
        add_model(app, HOUSE, FOAM);

        draw(app);

        test::eq(machine.calls.count("upload shader"), 1);
        test::eq(machine.calls.count("upload colors"), 1);
        test::eq(machine.calls.count("upload normals"), 1);
    };
}

fn void a_change_of_each_asset_of_a_material_gives_it_a_new_version() @test
{
    const String[*] MATERIALS = {
        `{ "color_map": 5 }`, `{ "normal_map": 5 }`, `{ "shader": 7, "textures": { "floor": 5 } }`, `{ "shader": 7 }`
    };
    foreach (i, text : MATERIALS)
    {
        @with_scene(; app::Application* app, Machine* machine)
        {
            machine.files[PLAIN_FILE].text = text;
            add_model(app, HOUSE, PLAIN);
            draw(app);
            ulong old = machine.materials[0].version;
            change(app, machine, i == MATERIALS.len - 1 ? PROGRAM_FILE : PICTURE_FILE, "new");

            draw(app);

            test::@check(machine.materials[0].version != old, "%s kept its version", text);
        };
    }
}

fn void a_texture_with_the_name_of_the_normal_map_has_no_colors() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[PLAIN_FILE].text = `{ "shader": 7, "textures": { "normal_map": 5 } }`;
        add_model(app, HOUSE, PLAIN);

        draw(app);

        test::eq(machine.calls.count("upload normals"), 1);
        test::eq(machine.calls.count("upload colors"), 0);
    };
}

fn void a_normal_map_is_not_uploaded_as_colors() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, BRICK);

        draw(app);

        graphics::Material brick = machine.materials[0];
        test::eq(machine.calls.count("upload colors"), 1);
        test::eq(machine.calls.count("upload normals"), 1);
        test::eq(brick.color_map && brick.normal_map && brick.color_map != brick.normal_map, true);
    };
}

fn void a_new_version_is_uploaded_and_the_old_one_dropped_after_the_scene() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, BRICK);
        draw(app);
        graphics::Material old = machine.materials[0];
        change(app, machine, PICTURE_FILE, "new pixels");
        machine.calls.free();
        machine.calls.init();

        draw(app);

        graphics::Material brick = machine.materials[0];
        test::eq(brick.color_map != old.color_map, true);
        test::eq(brick.version != old.version, true);
        test::eq(machine.calls.count("drop_texture"), 2);
        test::eq(machine.calls.count("drop_mesh"), 0);
        @pool()
        {
            sz dropped = place_of(machine, string::tformat("drop_texture %d", (uptr)old.color_map));
            test::eq(dropped > place_of(machine, "end_scene"), true);
        };
    };
}

fn void a_changed_material_has_its_new_values() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN);
        draw(app);
        ulong old = machine.materials[0].version;
        change(app, machine, PLAIN_FILE, `{ "roughness": 0.25 }`);

        draw(app);

        test::eq(machine.materials[0].roughness, 0.25f);
        test::eq(machine.materials[0].version != old, true);
    };
}

fn void a_material_that_does_not_change_keeps_its_version() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, BRICK);
        draw(app);
        ulong old = machine.materials[0].version;

        draw(app);

        test::eq(machine.materials[0].version, old);
    };
}

fn void an_asset_that_goes_is_dropped() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        ecs::Entity house = add_model(app, HOUSE, WAVE);
        draw(app);
        components::Renderer* look = app.world.get(house, components::Renderer);
        assets::unload(&app.assets, look);
        app.world.delete(house);

        draw(app);

        test::eq(machine.calls.count("drop_mesh"), 1);
        test::eq(machine.calls.count("drop_shader"), 1);
        test::eq(machine.calls.count("drop_texture"), 2);
        test::eq(app.renderer.resources.has_copies(), false);
    };
}

fn void a_picture_that_the_renderer_cannot_have_is_asked_one_time() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, BRICK);
        draw(app);
        machine.has_no_uploads = true;
        change(app, machine, PICTURE_FILE, "too large");

        draw(app);
        draw(app);

        test::eq(machine.calls.count("upload colors"), 3); // Two versions, and the message in place of the last one.
        test::eq((void*)machine.materials[0].color_map, null);
    };
}

fn void a_material_whose_shader_does_not_load_gives_no_values_for_it() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        machine.files[PROGRAM_FILE].text = "";
        add_model(app, HOUSE, WAVE);

        draw(app);

        test::eq((void*)machine.materials[0].shader, null);
        test::eq(app.renderer.resources.material({ WAVE }).values.len, 0);
    };
}

fn void a_material_gives_its_values_and_its_textures_by_name() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, WAVE);
        draw(app);

        graphics::Material wave = app.renderer.resources.material({ WAVE });

        test::eq(wave.values.len, 1);
        test::eq(wave.values[0].name, "speed");
        test::eq(wave.textures.len, 2);
        test::eq(wave.textures[0].name, "floor");
        test::eq(wave.textures[0].texture != wave.textures[1].texture, true);
    };
}

fn void a_model_that_is_not_there_has_no_mesh() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        test::eq((void*)app.renderer.resources.mesh({ HOUSE }), null);
        test::eq(machine.calls.count("upload"), 0);
    };
}

fn void clear_drops_each_copy_after_an_empty_scene() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, WAVE);
        draw(app);
        machine.calls.free();
        machine.calls.init();

        app.renderer.resources.clear();

        test::eq(machine.calls.at(0), "begin_scene");
        test::eq(machine.calls.at(1), "end_scene");
        test::eq(machine.calls.count("drop_"), 4);
        test::eq(app.renderer.resources.has_copies(), false);
    };
}

fn void clear_drops_a_mesh_that_is_the_only_copy() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN);
        app.renderer.resources.mesh({ HOUSE });

        app.renderer.resources.clear();

        test::eq(machine.calls.count("drop_mesh"), 1);
    };
}

fn void a_frame_after_a_clear_uploads_again() @test
{
    @with_scene(; app::Application* app, Machine* machine)
    {
        add_model(app, HOUSE, PLAIN);
        draw(app);
        app.renderer.resources.clear();

        draw(app);

        test::eq(machine.calls.count("upload mesh"), 2);
        test::eq(machine.calls.count("draw 2 with 3, 1 times"), 1);
    };
}
