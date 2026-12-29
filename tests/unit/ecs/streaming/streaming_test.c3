<* Tests of the realm of the world: which domains load around the camera, and what each file puts in the world. *>
module magic::tests::ecs::streaming;
import magic, magic::ecs::components, magic::tests::ecs::streaming::other;

// --- Public API ---

fn void a_domain_loads_when_the_camera_is_near() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);
        test::eq(@ok(world.try_load(REALM)), true);
        test::eq((ulong)marked(world, 7), 0UL);

        world.update();
        world.update();
        world.update();

        test::ne((ulong)marked(world, 7), 0UL);
        test::ne((ulong)marked(world, 8), 0UL);
        test::eq((ulong)marked(world, 10), 0UL);
    };
}

fn void one_update_loads_the_nearest_domain_only() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);
        test::eq(@ok(world.try_load(REALM)), true);

        world.update();

        test::ne((ulong)marked(world, 7), 0UL);
        test::eq((ulong)marked(world, 8), 0UL);
    };
}

fn void a_domain_unloads_when_the_camera_is_far() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = add_camera(world, 5);
        test::eq(@ok(world.try_load(REALM)), true);
        world.update();

        // Farther than the stream distance, and then farther than the distance to unload.
        world.get(camera, components::Transform).position.x = 19;
        world.update();
        test::ne((ulong)marked(world, 7), 0UL);
        world.get(camera, components::Transform).position.x = 21;
        world.update();

        test::eq((ulong)marked(world, 7), 0UL);
        test::eq(@catch(assets::try_get(&app.assets, FIRST)), assets::NOT_LOADED);
    };
}

fn void a_world_with_no_camera_loads_no_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(REALM)), true);

        world.update();

        test::eq((ulong)marked(world, 7), 0UL);
    };
}

fn void a_realm_with_no_stream_distance_loads_each_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "domain_size": 10, "domains": [{ "domain": 7 }, { "domain": 99, "cell": [1, 0, 0] },
            { "domain": 10, "cell": [500, 0, 0] }] }`;

        test::eq(@ok(world.try_load(REALM)), true);

        test::ne((ulong)marked(world, 7), 0UL);
        test::ne((ulong)marked(world, 10), 0UL);
    };
}

fn void a_domain_that_does_not_load_is_tried_one_time() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "domain_size": 10, "stream_distance": 8, "domains": [{ "domain": 99 }] }`;
        add_camera(world, 5);
        test::eq(@ok(world.try_load(REALM)), true);

        world.update();
        world.update();

        test::eq(machine.heard.count("No asset has the id 99."), 1);
    };
}

fn void an_entity_starts_at_the_corner_of_its_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 15);
        test::eq(@ok(world.try_load(REALM)), true);
        world.update();

        components::Transform* transform = world.get(marked(world, 8), components::Transform);

        test::eq(transform.position, (maths::Vector3){ 11, 2, 3 });
        test::eq(transform.scale, components::DEFAULT_TRANSFORM.scale);
    };
}

fn void an_entity_has_only_the_components_of_its_file() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);
        test::eq(@ok(world.try_load(REALM)), true);
        world.update();

        test::eq(world.get(marked(world, 7), Mark).extra, 3);
        test::eq(world.get(marked(world, 7), components::Transform), null);
    };
}

fn void an_entity_uses_its_assets_until_its_domain_unloads() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 25);
        test::eq(@ok(world.try_load(REALM)), true);
        world.update();
        test::eq(@ok(assets::try_get(&app.assets, PAINT)), true);

        world.unload();

        test::eq(@catch(assets::try_get(&app.assets, PAINT)), assets::NOT_LOADED);
    };
}

fn void an_asset_that_does_not_load_leaves_its_slot_empty() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 25);
        test::eq(@ok(world.try_load(REALM)), true);
        world.update();

        components::Renderer* renderer = world.get(marked(world, 10), components::Renderer);

        test::eq(renderer.model.id, 0UL);
        test::eq(renderer.materials[0].id, 5UL);
    };
}

fn void a_component_that_is_wrong_leaves_the_others() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "domain_size": 10, "globals": [
            { "Wings": {}, "Camera": { "far": "x" }, "tags": 3, "Mark": { "number": 1 } }] }`;

        test::eq(@ok(world.try_load(REALM)), true);

        test::ne((ulong)marked(world, 1), 0UL);
        test::eq(world.get(marked(world, 1), components::Camera), null);
        test::eq(
            machine.heard.count("realm 6: an entity has the component 'Wings', which nothing registered."),
            1
        );
    };
}

fn void a_realm_has_its_globals_from_the_start() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(REALM)), true);

        test::eq(world.globals.len(), 1);
        test::eq((ulong)world.globals[0], (ulong)marked(world, 1));
        test::eq(world.has_tag(world.globals[0], "sky"), true);
        test::eq(world.has_tag(world.globals[0], "ground"), false);
    };
}

fn void a_light_has_the_default_of_each_field_that_the_file_leaves_out() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "domain_size": 10, "globals": [{ "Light": { "kind": "SPOT", "range": 3 } }] }`;
        test::eq(@ok(world.try_load(REALM)), true);

        components::Light* light = world.get(world.globals[0], components::Light);

        test::eq(light.kind, components::LightKind.SPOT);
        test::eq(light.range, 3.0f);
        test::eq(light.intensity, components::DEFAULT_LIGHT.intensity);
    };
}

fn void unload_deletes_the_globals_and_no_other_entity_of_the_game() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = add_camera(world, 5);
        ecs::Entity weather = world.create();
        test::eq(@ok(world.try_load(REALM)), true);
        world.update();
        world.globals.push(weather);

        world.unload();

        test::eq(world.is_alive(weather), false);
        test::eq(world.is_alive(camera), true);
        test::eq((ulong)marked(world, 1), 0UL);
        test::eq((ulong)marked(world, 7), 0UL);
        test::eq(@catch(assets::try_get(&app.assets, REALM)), assets::NOT_LOADED);
    };
}

fn void a_realm_that_does_not_load_leaves_the_world_as_it_is() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(REALM)), true);

        test::eq(@catch(world.try_load({ 99 })), assets::NOT_LOADED);

        test::eq(world.realm.id, 6UL);
        test::ne((ulong)marked(world, 1), 0UL);
    };
}

fn void a_domain_that_loads_again_makes_its_entities_again() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 15);
        test::eq(@ok(world.try_load(REALM)), true);
        world.update();
        ecs::Entity old = marked(world, 8);

        test::eq(@ok(assets::try_reload(&app.assets, SECOND)), true);
        world.update();

        test::eq(world.is_alive(old), false);
        ecs::Entity made = marked(world, 8);
        test::eq(world.get(made, components::Transform).position, (maths::Vector3){ 11, 2, 3 });
    };
}

fn void a_realm_that_loads_again_keeps_the_globals_of_the_game() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity weather = world.create();
        test::eq(@ok(world.try_load(REALM)), true);
        world.globals.push(weather);

        machine.files[0].text = `{ "domain_size": 10, "globals": [{ "Mark": { "number": 2 } }] }`;
        test::eq(@ok(assets::try_reload(&app.assets, REALM)), true);
        world.update();

        test::eq((ulong)marked(world, 1), 0UL);
        test::ne((ulong)marked(world, 2), 0UL);
        test::eq(world.is_alive(weather), true);
        test::eq(world.globals.len(), 2);
    };
}

fn void a_component_type_with_the_name_of_another_is_refused() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(world.register(ecs::component_type{Mark}()), true);
        test::eq(world.register(ecs::component_type{other::Mark}()), false);
    };
}

<* A type that has the name of a component in a different module. *>
module magic::tests::ecs::streaming::other;

struct Mark
{
    int size;
}
