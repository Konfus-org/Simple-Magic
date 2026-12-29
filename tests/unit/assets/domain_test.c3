<* Tests of the domain: the components that its file gives, and the assets that it uses. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Domain} DOMAIN = { 7 };

// --- Public API ---

fn void an_entity_has_the_transform_of_its_file() @test
{
    @with_domain(`{ "entities": [{ "transform": { "position": [1, 2, 3], "scale": [4, 4, 4] } }] }`;
        assets::Registry* registry, assets::Domain* domain)
    {
        components::Transform transform = domain.entities[0].transform;

        test::eq(transform.position, (maths::Vector3){ 1, 2, 3 });
        test::eq(transform.scale, (maths::Vector3){ 4, 4, 4 });
    };
}

fn void an_entity_turns_by_the_angles_of_its_file() @test
{
    @with_domain(`{ "entities": [{ "transform": { "rotation": [10, 20, 30] } }] }`;
        assets::Registry* registry, assets::Domain* domain)
    {
        test::eq(domain.entities[0].transform.rotation.v, maths::rotation(10, 20, 30).v);
    };
}

fn void an_entity_with_no_transform_has_the_default_one() @test
{
    @with_domain(`{ "entities": [{}] }`; assets::Registry* registry, assets::Domain* domain)
    {
        components::Transform transform = domain.entities[0].transform;

        test::eq(transform.scale, components::DEFAULT_TRANSFORM.scale);
        test::eq(transform.rotation.v, components::DEFAULT_TRANSFORM.rotation.v);
    };
}

fn void a_camera_has_the_default_of_each_field_that_the_file_leaves_out() @test
{
    @with_domain(`{ "entities": [{ "camera": { "far": 5 } }] }`; assets::Registry* registry, assets::Domain* domain)
    {
        components::Camera camera = domain.entities[0].camera;

        test::eq(camera.far, 5.0f);
        test::eq(camera.near, components::DEFAULT_CAMERA.near);
        test::eq(camera.field_of_view, components::DEFAULT_CAMERA.field_of_view);
    };
}

fn void an_entity_has_only_the_components_of_its_file() @test
{
    @with_domain(`{ "entities": [{ "camera": {} }, { "renderer": {} }] }`;
        assets::Registry* registry, assets::Domain* domain)
    {
        test::eq(domain.entities[0].has_camera, true);
        test::eq(domain.entities[0].has_renderer, false);
        test::eq(domain.entities[1].has_camera, false);
        test::eq(domain.entities[1].has_renderer, true);
    };
}

fn void a_domain_loads_the_materials_of_its_entities() @test
{
    @with_domain(`{ "entities": [{ "renderer": { "materials": [8] } }] }`;
        assets::Registry* registry, assets::Domain* domain)
    {
        test::@check(@ok(assets::try_get(registry, domain.entities[0].renderer.materials[0])));
    };
}

fn void a_domain_unloads_the_materials_of_its_entities() @test
{
    @with_domain(`{ "entities": [{ "renderer": { "materials": [8] } }] }`;
        assets::Registry* registry, assets::Domain* domain)
    {
        assets::unload(registry, DOMAIN);

        test::eq(@catch(assets::try_get(registry, MATERIAL)), assets::NOT_LOADED);
    };
}

fn void an_asset_that_does_not_load_leaves_its_slot_empty() @test
{
    @with_domain(`{ "entities": [{ "renderer": { "model": 99, "materials": [98, 8] } }] }`;
        assets::Registry* registry, assets::Domain* domain)
    {
        components::Renderer renderer = domain.entities[0].renderer;

        test::eq(renderer.model.id, 0UL);
        test::eq(renderer.materials[0].id, 0UL);
        test::eq(renderer.materials[1].id, 8UL);
    };
}

fn void a_domain_with_too_many_materials_does_not_load() @test
{
    FakeFile[*] files = {
        { "a.domain", `{ "entities": [{ "renderer": { "materials": [1, 2, 3, 4, 5, 6, 7, 8, 9] } }] }` },
        { "a.domain.meta", `{ "id": 7, "type": "Domain" }` },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        test::eq(@catch(assets::try_load(&app.assets, DOMAIN)), assets::NOT_LOADED);
    };
}

// --- Private API ---

<* Runs the body with the domain that the text of a file makes, beside the material 8. *>
macro @with_domain(String text; @body(assets::Registry* registry, assets::Domain* domain))
{
    FakeFile[*] files = {
        { "a.domain", text },
        { "a.domain.meta", `{ "id": 7, "type": "Domain" }` },
        { "a.material", "{}" },
        { "a.material.meta", `{ "id": 8, "type": "Material" }` },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        assets::Domain* domain = assets::try_load(&app.assets, DOMAIN) ?? null;
        test::ne(domain, null);
        @body(&app.assets, domain);
    };
}
