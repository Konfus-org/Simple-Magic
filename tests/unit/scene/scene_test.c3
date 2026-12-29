<* Tests of the scene: what a domain puts in the world and takes away. *>
module magic::tests::scene;
import magic;

// --- Public API ---

fn void load_puts_an_entity_at_its_place_in_the_realm() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(SECOND)));

        components::Transform* transform = app.world.get(1, components::Transform);
        test::eq(transform.position, (maths::Vector3){ 11, 2, -17 });
    };
}

fn void load_gives_an_entity_the_components_of_the_domain() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));

        test::eq(app.world.get(1, components::Camera).far, 5.0f);
    };
}

fn void load_of_a_loaded_domain_makes_no_entity() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));

        test::@check(@ok(scene.try_load(FIRST)));

        test::eq(app.world.is_alive(2), false);
    };
}

fn void load_refuses_a_domain_that_is_not_in_the_realm() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::eq(@catch(scene.try_load(OUTSIDE)), scene::NOT_IN_REALM);
    };
}

fn void load_with_no_realm_gives_a_fault() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        scene.close();

        test::eq(@catch(scene.try_load(FIRST)), scene::NOT_IN_REALM);
    };
}

fn void a_domain_that_does_not_load_is_not_loaded() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::eq(@catch(scene.try_load({ 99 })), assets::NOT_LOADED);

        test::eq(scene.is_loaded({ 99 }), false);
    };
}

fn void unload_deletes_only_the_entities_of_the_domain() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));
        test::@check(@ok(scene.try_load(SECOND)));

        scene.unload(FIRST);

        test::eq(app.world.is_alive(1), false);
        test::eq(app.world.is_alive(2), true);
    };
}

fn void unload_frees_the_asset_of_the_domain() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));

        scene.unload(FIRST);

        test::eq(@catch(assets::try_get(&app.assets, FIRST)), assets::NOT_LOADED);
    };
}

fn void is_loaded_is_true_from_the_load_to_the_unload() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::eq(scene.is_loaded(FIRST), false);
        test::@check(@ok(scene.try_load(FIRST)));
        test::eq(scene.is_loaded(FIRST), true);

        scene.unload(FIRST);

        test::eq(scene.is_loaded(FIRST), false);
    };
}

fn void a_domain_that_a_new_loader_reads_keeps_its_materials() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(PAINTED)));

        app.assets.register(assets::domain_loader());
        (void)app.try_update();

        test::@check(@ok(assets::try_get(&app.assets, PAINT)));
    };
}

fn void a_domain_that_loads_again_makes_its_entities_again() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(SECOND)));

        test::@check(@ok(assets::try_reload(&app.assets, SECOND)));
        (void)app.try_update();

        test::eq(app.world.is_alive(1), false);
        test::eq(app.world.get(2, components::Transform).position, (maths::Vector3){ 11, 2, -17 });
    };
}

fn void a_realm_that_loads_again_moves_its_domains() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(SECOND)));

        machine.files[0].text = `{ "domain_size": 10, "domains": [{ "domain": 8, "cell": [5, 0, 0] }] }`;
        test::@check(@ok(assets::try_reload(&app.assets, REALM)));
        (void)app.try_update();

        test::eq(app.world.is_alive(1), false);
        test::eq(app.world.get(2, components::Transform).position, (maths::Vector3){ 51, 2, 3 });
    };
}

fn void a_domain_that_stays_the_same_keeps_its_entities() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));

        (void)app.try_update();

        test::eq(app.world.is_alive(1), true);
    };
}

fn void close_deletes_the_entities_of_each_domain() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));
        test::@check(@ok(scene.try_load(SECOND)));

        scene.close();

        test::eq(app.world.is_alive(1), false);
        test::eq(app.world.is_alive(2), false);
    };
}

fn void close_unloads_the_realm() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        scene.close();

        test::eq(scene.current(), null);
        test::eq(@catch(assets::try_get(&app.assets, REALM)), assets::NOT_LOADED);
    };
}

fn void open_closes_the_domains_of_the_realm_before() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));

        test::@check(@ok(scene.try_open(REALM)));

        test::eq(scene.is_loaded(FIRST), false);
        test::eq(scene.current().domain_size, 10.0f);
    };
}

fn void a_realm_that_does_not_load_leaves_the_scene_as_it_is() @test
{
    @with_scene(; app::Application* app, scene::Scene* scene, Machine* machine)
    {
        test::@check(@ok(scene.try_load(FIRST)));

        test::eq(@catch(scene.try_open({ 99 })), assets::NOT_LOADED);

        test::eq(scene.realm.id, 6UL);
        test::eq(scene.is_loaded(FIRST), true);
    };
}
