<* Tests of the domains of the world: which entities a load makes, and what an unload takes away. *>
module magic::tests::ecs::domains;
import std::collections::list, magic, magic::ecs::components;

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

fn void a_domain_with_an_unknown_id_is_loaded_with_no_entities() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(FIRST)), true);

        ecs::LoadedDomain unknown = world.try_load({ 99 }, { 3, 0, 0 }) ?? 0;

        test::ne((ulong)marked(world, 7), 0UL);
        test::eq(world.is_loaded(unknown), true);
        test::eq(world.is_loaded_at({ 99 }, { 3, 0, 0 }), true);
        List{ecs::MissingDomain} missing;
        missing.init(mem);
        defer missing.free();
        world.find_missing_domains(&missing);
        test::eq(missing.len(), 1);
        test::eq(missing[0].asset.asset_id(), 99UL);
        test::eq(missing[0].position.x, 3.0f);

        world.unload(unknown);

        world.find_missing_domains(&missing);
        test::eq(missing.len(), 0);
        test::eq(machine.heard.problems, 1);
    };
}

fn void a_domain_whose_id_comes_later_gets_its_entities() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        const assets::Handle{assets::Domain} NEW = { 77 };
        ecs::LoadedDomain domain = world.try_load(NEW) ?? 0;
        world.reload();
        test::eq((ulong)marked(world, 7), 0UL);
        machine.files[1].text = `{ "id": 77 }`;

        app.assets.reload("Assets/a.domain");
        world.reload();

        test::ne((ulong)marked(world, 7), 0UL);
        world.unload(domain);
        test::@error(assets::try_get(&app.assets, NEW), assets::NOT_LOADED);
    };
}

fn void a_domain_of_the_wrong_type_gives_one_error() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load({ PAINT.id })), true);

        for (usz i; i < 3; i++) world.reload();

        test::eq(machine.heard.problems, 1);
    };
}

fn void a_domain_whose_type_gets_right_gets_its_entities() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[1].text = `{ "id": 7, "type": "Material" }`;
        app.assets.reload("Assets/a.domain");
        ecs::LoadedDomain domain = world.try_load(FIRST) ?? 0;
        test::eq((ulong)marked(world, 7), 0UL);
        machine.files[1].text = `{ "id": 7, "type": "Domain" }`;

        app.assets.reload("Assets/a.domain");
        world.reload();

        test::ne((ulong)marked(world, 7), 0UL);
        world.unload(domain);
        test::@error(assets::try_get(&app.assets, FIRST), assets::NOT_LOADED);
    };
}

fn void an_empty_handle_loads_no_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::@error(world.try_load({}), assets::NOT_LOADED);
    };
}

fn void a_broken_domain_gets_its_entities_when_its_file_is_right() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        String text = machine.files[0].text;
        machine.files[0].text = "{";
        test::eq(@ok(world.try_load(FIRST)), true);
        test::eq((ulong)marked(world, 7), 0UL);
        machine.files[0].text = text;

        app.assets.reload("Assets/a.domain");
        world.reload();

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

fn void a_handle_to_no_asset_keeps_its_id() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(THIRD)), true);

        components::Renderer* renderer = world.get(marked(world, 10), components::Renderer);

        test::eq(renderer.model.has_failed(), true);
        test::eq(renderer.model.asset_id(), 99UL);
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
        (void)app.gems.find("entities").try_reload();

        test::eq((ulong)marked(world, 7), 0UL);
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

fn void a_changed_domain_makes_its_entities_again_at_its_place() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::LoadedDomain domain = world.try_load(SECOND, { 10, 0, -5 }) ?? 0;
        test::eq(@ok(world.try_load(FIRST)), true);
        ecs::Entity other = marked(world, 7);
        machine.files[2].text = `{ "entities": [
            { "Transform": { "position": [4, 0, 0] }, "Mark": { "number": 21 } }, { "Mark": { "number": 22 } }] }`;

        app.assets.reload("Assets/b.domain");
        world.reload();

        test::eq((ulong)marked(world, 8), 0UL);
        test::eq(world.get(marked(world, 21), components::Transform).position, (maths::Vector3){ 14, 0, -5 });
        test::ne((ulong)marked(world, 22), 0UL);
        test::eq(world.is_loaded(domain), true);
        test::eq((ulong)marked(world, 7), (ulong)other);

        world.unload(domain);
        test::eq((ulong)marked(world, 21), 0UL);
    };
}

fn void reload_leaves_a_domain_that_did_not_change() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(FIRST)), true);
        ecs::Entity made = marked(world, 7);

        world.reload();

        test::eq((ulong)marked(world, 7), (ulong)made);
    };
}

fn void a_changed_domain_that_is_broken_keeps_its_entities() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(FIRST)), true);
        ecs::Entity made = marked(world, 7);
        machine.files[0].text = `{ "entities": [`;

        app.assets.reload("Assets/a.domain");
        world.reload();

        test::eq((ulong)marked(world, 7), (ulong)made);
    };
}

fn void a_domain_whose_file_is_gone_has_no_entities_until_it_is_back() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::LoadedDomain domain = world.try_load(FIRST) ?? 0;
        machine.file_stamps[0] = 0;
        app.assets.unregister("Assets/a.domain");
        world.reload();
        test::eq((ulong)marked(world, 7), 0UL);
        test::eq(world.is_loaded(domain), true);
        machine.file_stamps[0] = 2;

        app.assets.register("Assets/a.domain");
        world.reload();

        test::ne((ulong)marked(world, 7), 0UL);
        world.unload(domain);
        test::eq((ulong)marked(world, 7), 0UL);
    };
}

fn void a_changed_domain_keeps_an_asset_that_it_still_uses() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::LoadedDomain third = world.try_load(THIRD) ?? 0;
        ulong version = assets::try_version(&app.assets, PAINT) ?? 0;

        app.assets.reload("Assets/c.domain");
        world.reload();

        test::ne(version, 0UL);
        test::eq(assets::try_version(&app.assets, PAINT) ?? 0, version);
        world.unload(third);
        test::eq(@catch(assets::try_get(&app.assets, PAINT)), assets::NOT_LOADED);
    };
}

fn void an_entity_keeps_the_id_of_an_asset_that_is_broken() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[6].text = "{";
        test::eq(@ok(world.try_load(THIRD)), true);
        test::eq(world.get(marked(world, 10), components::Renderer).materials[0].id, PAINT.id);
        test::eq(@catch(assets::try_get(&app.assets, PAINT)), assets::NOT_LOADED);
        machine.files[6].text = "{}";

        app.assets.reload("Assets/c.material");

        test::eq(@ok(assets::try_get(&app.assets, PAINT)), true);
    };
}

fn void the_app_reloads_a_changed_domain() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(FIRST)), true);
        machine.running = true;
        support::frame_at(app, machine, 1);
        machine.files[0].text = `{ "entities": [{ "Mark": { "number": 30 } }] }`;
        machine.file_stamps[0] = 2;

        support::frame_at(app, machine, 300);
        support::frame_at(app, machine, 600);

        test::eq((ulong)marked(world, 7), 0UL);
        test::ne((ulong)marked(world, 30), 0UL);
    };
}
