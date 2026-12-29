<* Tests of the realm: the places of its domains, and its sun. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const assets::Handle{assets::Realm} REALM = { 6 };

const assets::Handle{assets::Domain} DOMAIN = { 7 };

// --- Public API ---

fn void a_realm_has_the_places_of_its_file() @test
{
    @with_realm(`{ "domain_size": 50, "domains": [{ "domain": 7, "cell": [1, 0, -2] }] }`;
        assets::Registry* registry, assets::Realm* realm)
    {
        test::ne(realm, null);
        test::eq(realm.domain_size, 50.0f);
        test::eq(realm.domains[0].domain.id, 7UL);
        test::eq(realm.domains[0].cell, (int[<3>]){ 1, 0, -2 });
    };
}

fn void a_realm_loads_none_of_its_domains() @test
{
    @with_realm(`{ "domain_size": 50, "domains": [{ "domain": 7 }] }`;
        assets::Registry* registry, assets::Realm* realm)
    {
        test::ne(realm, null);
        test::eq(@catch(assets::try_get(registry, DOMAIN)), assets::NOT_LOADED);
    };
}

fn void the_sun_has_the_default_of_each_field_that_the_file_leaves_out() @test
{
    @with_realm(`{ "domain_size": 50, "sun": { "intensity": 5 } }`; assets::Registry* registry, assets::Realm* realm)
    {
        test::ne(realm, null);
        test::eq(realm.sun.intensity, 5.0f);
        test::eq(realm.sun.direction, assets::DEFAULT_SUN.direction);
        test::eq(realm.sun.color, assets::DEFAULT_SUN.color);
    };
}

fn void a_realm_with_no_domain_size_does_not_load() @test
{
    @with_realm(`{ "domains": [] }`; assets::Registry* registry, assets::Realm* realm)
    {
        test::eq(realm, null);
    };
}

fn void a_realm_with_one_domain_in_two_cells_does_not_load() @test
{
    @with_realm(`{ "domain_size": 50, "domains": [{ "domain": 7 }, { "domain": 7, "cell": [1, 0, 0] }] }`;
        assets::Registry* registry, assets::Realm* realm)
    {
        test::eq(realm, null);
    };
}

fn void a_realm_whose_sun_has_no_direction_does_not_load() @test
{
    @with_realm(`{ "domain_size": 50, "sun": { "direction": [0, 0, 0] } }`;
        assets::Registry* registry, assets::Realm* realm)
    {
        test::eq(realm, null);
    };
}

fn void a_realm_with_a_negative_stream_distance_does_not_load() @test
{
    @with_realm(`{ "domain_size": 50, "stream_distance": -1 }`; assets::Registry* registry, assets::Realm* realm)
    {
        test::eq(realm, null);
    };
}

fn void the_distance_to_a_cell_is_the_one_to_its_nearest_place() @test
{
    assets::Realm realm = { .domain_size = 10 };

    test::eq(realm.distance_to({ 1, 0, 0 }, { 15, 5, 5 }), 0.0f);
    test::eq(realm.distance_to({ 1, 0, 0 }, { 6, 5, 5 }), 4.0f);
    test::eq(realm.distance_to({ -1, 0, 0 }, { 3, 14, 5 }), 5.0f);
}

// --- Private API ---

<* Runs the body with the realm that the text of a file makes, or null, beside the empty domain 7. *>
macro @with_realm(String text; @body(assets::Registry* registry, assets::Realm* realm))
{
    FakeFile[*] files = {
        { "a.realm", text },
        { "a.realm.meta", `{ "id": 6, "type": "Realm" }` },
        { "a.domain", "{}" },
        { "a.domain.meta", `{ "id": 7, "type": "Domain" }` },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        assets::Realm* realm = assets::try_load(&app.assets, REALM) ?? null;
        @body(&app.assets, realm);
    };
}
