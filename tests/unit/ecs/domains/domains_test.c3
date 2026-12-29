<* Tests of the domains of the world: which entities a load makes, and what an unload takes away. *>
module magic::tests::ecs::domains;
import magic, magic::ecs::components, magic::tests::ecs::domains::other;

// --- Public API ---

fn void a_load_makes_the_entities_of_the_file() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(FIRST)), true);

        ecs::Entity made = marked(world, 7);
        test::eq(world.is_alive(made), true);
        test::eq(world.get(made, Mark).extra, 3);
        test::eq(world.get(made, components::Transform), null);
        test::eq(world.has_tag(made, "sky"), true);
        test::eq(world.has_tag(made, "ground"), false);
    };
}

fn void an_entity_starts_at_the_place_of_its_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(SECOND, { 10, 0, -5 })), true);

        components::Transform* transform = world.get(marked(world, 8), components::Transform);

        test::eq(transform.position, (maths::Vector3){ 11, 2, -2 });
        test::eq(transform.scale, components::DEFAULT_TRANSFORM.scale);
    };
}

fn void a_load_in_a_loop_puts_the_entity_at_its_place() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        // An ECS gem does not give a component that is new in the loop.
        world.entities.get = fn(w, entity, component) => null;
        test::eq(@ok(world.try_load(SECOND, { 10, 0, 0 })), true);
        world.entities.get = ENTITIES.get;

        test::eq(world.get(marked(world, 8), components::Transform).position.x, 11.0f);
    };
}

fn void one_domain_can_be_in_two_places() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::LoadedDomain first = world.try_load(SECOND) ?? 0;
        ecs::LoadedDomain second = world.try_load(SECOND, { 10, 0, 0 }) ?? 0;

        world.unload(first);

        test::eq(world.is_loaded(first), false);
        test::eq(world.is_loaded(second), true);
        test::eq(world.get(marked(world, 8), components::Transform).position.x, 11.0f);
    };
}

fn void unload_deletes_the_entities_of_the_domain_and_no_others() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity player = world.create();
        ecs::LoadedDomain first = world.try_load(FIRST) ?? 0;
        test::eq(@ok(world.try_load(SECOND)), true);

        world.unload(first);

        test::eq((ulong)marked(world, 7), 0UL);
        test::ne((ulong)marked(world, 8), 0UL);
        test::eq(world.is_alive(player), true);
        test::eq(@catch(assets::try_get(&app.assets, FIRST)), assets::NOT_LOADED);
    };
}

fn void a_second_unload_does_nothing() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::LoadedDomain first = world.try_load(FIRST) ?? 0;
        world.unload(first);
        ecs::LoadedDomain again = world.try_load(FIRST) ?? 0;

        world.unload(first);

        test::eq(world.is_loaded(again), true);
        test::ne((ulong)marked(world, 7), 0UL);
    };
}

fn void unload_all_leaves_only_the_entities_of_the_game() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity player = world.create();
        test::eq(@ok(world.try_load(FIRST)), true);
        test::eq(@ok(world.try_load(SECOND)), true);

        world.unload_all();

        test::eq((ulong)marked(world, 7), 0UL);
        test::eq((ulong)marked(world, 8), 0UL);
        test::eq(world.is_alive(player), true);
    };
}

fn void a_domain_that_does_not_load_leaves_the_world_as_it_is() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(FIRST)), true);

        test::eq(@catch(world.try_load({ 99 })), assets::NOT_LOADED);

        test::ne((ulong)marked(world, 7), 0UL);
    };
}

fn void an_entity_uses_its_assets_until_its_domain_unloads() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::LoadedDomain third = world.try_load(THIRD) ?? 0;
        test::eq(@ok(assets::try_get(&app.assets, PAINT)), true);

        world.unload(third);

        test::eq(@catch(assets::try_get(&app.assets, PAINT)), assets::NOT_LOADED);
    };
}

fn void an_asset_that_does_not_load_leaves_its_slot_empty() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(THIRD)), true);

        components::Renderer* renderer = world.get(marked(world, 10), components::Renderer);

        test::eq(renderer.model.id, 0UL);
        test::eq(renderer.materials[0].id, 5UL);
    };
}

fn void a_component_that_is_wrong_leaves_the_others() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [
            { "Wings": {}, "Camera": { "far": "x" }, "tags": 3, "Mark": { "number": 1 } }] }`;

        test::eq(@ok(world.try_load(FIRST)), true);

        test::ne((ulong)marked(world, 1), 0UL);
        test::eq(world.get(marked(world, 1), components::Camera), null);
        test::eq(
            machine.heard.count("Domain 7: an entity has the component 'Wings', which nothing registered."),
            1
        );
    };
}

fn void a_light_has_the_default_of_each_field_that_the_file_leaves_out() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [
            { "Light": { "kind": "SPOT", "range": 3 }, "Mark": { "number": 1 } }] }`;
        test::eq(@ok(world.try_load(FIRST)), true);

        components::Light* light = world.get(marked(world, 1), components::Light);

        test::eq(light.kind, components::LightKind.SPOT);
        test::eq(light.range, 3.0f);
        test::eq(light.intensity, components::DEFAULT_LIGHT.intensity);
    };
}

fn void a_new_gem_for_the_entities_gets_a_world_with_no_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.libraries[0] = ENTITIES_GEM;
        test::eq(@ok(world.try_load(FIRST)), true);

        test::eq(@ok(app.gems.try_load(app, "Gems/" +++ ENTITIES_GEM_FILE)), true);

        test::eq((ulong)marked(world, 7), 0UL);
    };
}

fn void the_domains_go_before_the_gem_of_their_entities() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.libraries[0] = ENTITIES_GEM;
        test::eq(@ok(app.gems.try_load(app, "Gems/" +++ ENTITIES_GEM_FILE)), true);
        test::eq(@ok(world.try_load(FIRST)), true);

        app.gems.unload(app.gems.find("entities"));

        world.entities = ENTITIES;
        test::eq((ulong)marked(world, 7), 0UL);
    };
}

fn void a_hot_reload_that_adds_the_entities_gets_a_world_with_no_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.libraries[0] = ENTITIES_GEM;
        machine.libraries[0].describe = &describe_no_entities;
        test::eq(@ok(app.gems.try_load(app, "Gems/" +++ ENTITIES_GEM_FILE)), true);
        test::eq(@ok(world.try_load(FIRST)), true);

        machine.libraries[0].describe = &describe_entities;
        app.gems.find("entities").reload();

        test::eq((ulong)marked(world, 7), 0UL);
    };
}

fn void the_eye_is_the_first_camera_that_can_see() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::@error(world.try_find_eye(), NOT_FOUND);
        ecs::Entity off = world.create();
        world.set(off, components::DEFAULT_TRANSFORM);
        world.set(off, (components::Camera){ .near = 1, .far = 10 });
        ecs::Entity lost = world.create();
        world.set(lost, (components::Transform){ .position = { float::nan, 0, 0 } });
        world.set(lost, components::DEFAULT_CAMERA);
        ecs::Entity seeing = world.create();
        world.set(seeing, (components::Transform){ .position = { 4, 0, 0 } });
        world.set(seeing, components::DEFAULT_CAMERA);

        ecs::Eye? eye = world.try_find_eye();

        test::eq(@ok(eye), true);
        test::eq((eye ?? (ecs::Eye){}).transform.position.x, 4.0f);
    };
}

fn void a_domain_is_loaded_only_at_its_place() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::LoadedDomain domain = world.try_load(SECOND, { 10, 0, -5 }) ?? 0;

        test::eq(world.is_loaded_at(SECOND, { 10, 0, -5 }), true);
        test::eq(world.is_loaded_at(SECOND, { 10.001, 0, -5 }), true);
        test::eq(world.is_loaded_at(SECOND, { 11, 0, -5 }), false);
        test::eq(world.is_loaded_at(FIRST, { 10, 0, -5 }), false);

        world.unload(domain);
        test::eq(world.is_loaded_at(SECOND, { 10, 0, -5 }), false);
    };
}

fn void unregister_removes_the_component_type_with_the_same_defaults() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [{ "Mark": { "number": 1 } }] }`;
        Mark first = { .extra = 1 };
        Mark second = { .extra = 2 };
        world.register(ecs::component_type{Mark}(&first));
        world.register(ecs::component_type{Mark}(&second));

        world.unregister(ecs::component_type{Mark}(&first));

        test::eq(@ok(world.try_load(FIRST)), true);
        test::eq(world.get(marked(world, 1), Mark).extra, 2);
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
module magic::tests::ecs::domains::other;

struct Mark
{
    int size;
}
