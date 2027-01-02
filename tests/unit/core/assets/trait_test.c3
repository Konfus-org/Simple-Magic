<* Tests of the traits: the data that the meta file of an asset has for a gem. *>
module magic::tests::assets;
import magic, magic::tests::assets::other;

// --- Types ---

<* A trait with memory of its own. *>
struct Scent
{
    int strength;
    String name; // Owned.
}

// --- Public API ---

fn void an_asset_has_the_trait_of_its_meta_file() @test
{
    @with_trait(`{ "strength": 5, "name": "pine" }`; assets::Registry* registry, Machine* machine)
    {
        Scent* scent = assets::try_get_trait{Scent}(registry, FIRST)!!; // The asset has no user.

        test::eq(scent.strength, 5);
        test::eq(scent.name, "pine");
        test::eq(assets::try_get_trait{Scent}(registry, FIRST)!! == scent, true);
    };
}

fn void an_asset_with_no_trait_has_none_and_no_error() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_trait(assets::trait_type{Scent}());

        for (int i; i < 2; i++) test::@error(assets::try_get_trait{Scent}(registry, FIRST), NOT_FOUND);
        test::@error(assets::try_get_trait{Scent}(registry, SECOND), NOT_FOUND);

        test::eq(machine.heard.count("first.txt"), 0);
    };
}

fn void a_trait_type_that_is_not_registered_gives_no_trait() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        assets::try_get_trait{Scent}(registry, FIRST)!!;

        registry.unregister_trait(assets::trait_type{Scent}());

        test::@error(assets::try_get_trait{Scent}(registry, FIRST), NOT_FOUND);
    };
}

fn void a_trait_type_that_comes_late_gives_its_traits() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        registry.unregister_trait(assets::trait_type{Scent}());
        test::@error(assets::try_get_trait{Scent}(registry, FIRST), NOT_FOUND);

        registry.register_trait(assets::trait_type{Scent}());

        test::eq(assets::try_get_trait{Scent}(registry, FIRST)!!.strength, 5);
    };
}

fn void a_field_that_the_meta_file_leaves_out_has_its_default() @test
{
    @with_trait(`{ "name": "pine" }`; assets::Registry* registry, Machine* machine)
    {
        Scent defaults = { .strength = 3 };
        registry.unregister_trait(assets::trait_type{Scent}());
        registry.register_trait(assets::trait_type{Scent}(&defaults));

        test::eq(assets::try_get_trait{Scent}(registry, FIRST)!!.strength, 3);
    };
}

fn void a_wrong_trait_gets_one_line_in_the_log() @test
{
    String[*] wrong = { `{ "strength": "much" }`, `{ "name": "pine", "strength": -1 }` };
    foreach (trait : wrong)
    {
        @with_trait(trait; assets::Registry* registry, Machine* machine)
        {
            for (int i; i < 2; i++) test::eq(@ok(assets::try_get_trait{Scent}(registry, FIRST)), false);

            test::eq(machine.heard.count("'Assets/first.txt' has a wrong trait 'Scent'"), 1);
        };
    }
}

fn void a_trait_type_with_the_name_of_another_is_refused() @test
{
    @with_trait(`{}`; assets::Registry* registry, Machine* machine)
    {
        test::eq(registry.register_trait(assets::trait_type{other::Scent}()), false);

        test::eq(machine.heard.count("other.Scent' is not registered: "), 1);
        test::@error(assets::try_get_trait{other::Scent}(registry, FIRST), NOT_FOUND);
        test::eq(registry.register_trait(assets::trait_type{Scent}()), true); // A gem that loads again.
    };
}

fn void a_change_of_the_meta_file_changes_the_trait() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        assets::try_get_trait{Scent}(registry, FIRST)!!;
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;

        registry.reload("Assets/first.txt.meta");

        test::eq(assets::try_get_trait{Scent}(registry, FIRST)!!.strength, 6);
    };
}

fn void an_asset_whose_file_is_gone_has_no_trait() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        assets::try_get_trait{Scent}(registry, FIRST)!!;

        registry.unregister("Assets/first.txt");

        test::eq(@ok(assets::try_get_trait{Scent}(registry, FIRST)), false);
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;
        registry.register("Assets/first.txt");
        test::eq(assets::try_get_trait{Scent}(registry, FIRST)!!.strength, 6);
    };
}

fn void a_part_has_the_trait_of_its_asset() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note} part = assets::part(registry, FIRST, 1);

        test::eq(assets::try_get_trait{Scent}(registry, part)!!.strength, 5);

        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;
        registry.reload("Assets/first.txt.meta");
        test::eq(assets::try_get_trait{Scent}(registry, part)!!.strength, 6);
    };
}

fn void a_bake_step_can_read_the_trait() @test
{
    @with_trait(`{ "name": "pine" }`; assets::Registry* registry, Machine* machine)
    {
        registry.register_loader(assets::baked_loader{Note}({ "txt" }, &try_read_note));
        registry.register_bake_step(assets::bake_step{Note}(&try_add_scent));

        test::eq(assets::try_load(registry, FIRST)!!.text, "pine");

        machine.files[1].text = `{ "id": 1, "Scent": { "name": "rose" } }`;
        registry.reload("Assets/first.txt.meta");
        test::eq(text_of(registry, FIRST), "rose");
    };
}

fn void try_reload_reads_the_trait_again() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        assets::try_load(registry, FIRST)!!;
        assets::try_get_trait{Scent}(registry, FIRST)!!;
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;

        assets::try_reload(registry, FIRST)!!;

        test::eq(assets::try_get_trait{Scent}(registry, FIRST)!!.strength, 6);
    };
}

fn void a_bake_with_a_wrong_trait_names_the_trait_in_the_log() @test
{
    @with_trait(`{ "strength": "much" }`; assets::Registry* registry, Machine* machine)
    {
        registry.register_loader(assets::baked_loader{Note}({ "txt" }, &try_read_note));
        registry.register_bake_step(assets::bake_step{Note}(&try_add_scent));

        test::@error(assets::try_load(registry, FIRST), assets::NOT_LOADED);

        test::eq(machine.heard.count("'Assets/first.txt' has a wrong trait 'Scent': "), 1);
    };
}

<* The watch gives a change only after the file is quiet, so an asset can load before. *>
fn void a_load_reads_the_trait_again() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        assets::try_get_trait{Scent}(registry, FIRST)!!;
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;

        assets::try_load(registry, FIRST)!!;

        test::eq(assets::try_get_trait{Scent}(registry, FIRST)!!.strength, 6);
    };
}

fn void try_read_trait_says_what_is_wrong() @test => @pool()
{
    @with_trait(`{}`; assets::Registry* registry, Machine* machine)
    {
        assets::Source source = { .registry = registry, .path = "a" };
        source.meta = `{ "id": 1, "Scent": { "strength": -1 } }`;
        test::@error(assets::try_read_trait{Scent}(&source), NOT_FOUND); // From `try_check`.

        source.meta = `{ "id": 1 }`;
        test::@error(assets::try_read_trait{Scent}(&source), NOT_FOUND);

        source.meta = `{ "id": 1, "Scent": { "strength": 4 } }`;
        test::eq(assets::try_read_trait{Scent}(&source)!!.strength, 4);
        registry.unregister_trait(assets::trait_type{Scent}());
        test::@error(assets::try_read_trait{Scent}(&source), NOT_FOUND);
    };
}

// --- Private API ---

<*
 @param [&in] self
 @return? NOT_FOUND
*>
fn void? Scent.try_check(&self)
{
    if (self.strength < 0) return NOT_FOUND~;
}

<* Runs the body with a note that has the trait `Scent` with the JSON `trait`. *>
macro @with_trait(String trait; @body(assets::Registry* registry, Machine* machine))
{
    @pool()
    {
        FakeFile[*] files = {
            FIRST_FILE, { "first.txt.meta", string::tformat(`{ "id": 1, "Scent": %s }`, trait) }
        };
        @with_assets(files[..]; assets::Registry* registry, Machine* machine)
        {
            registry.register_trait(assets::trait_type{Scent}());
            @body(registry, machine);
        };
    };
}

<*
 @param [&in] source
 @param [&inout] note
*>
fn Note[]? try_add_scent(assets::Source* source, Note* note) => @pool()
{
    Scent scent = assets::try_read_trait{Scent}(source)!;
    note.text.free(source.registry.allocator);
    note.text = scent.name.copy(source.registry.allocator);
    return {};
}

module magic::tests::assets::other;

struct Scent
{
    int strength;
}
