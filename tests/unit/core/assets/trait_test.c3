<* Tests of the traits: the data that the meta file of an asset has for a gem. *>
module magic::tests::assets;
import magic, magic::tests::assets::other;

// --- Constants and faults ---

faultdef TOO_WEAK;

// --- Types ---

<* A trait with memory of its own. *>
struct Scent
{
    int strength;
    String name; // Owned.
}

struct Shade
{
    int depth;
}

struct Bundle <Inside>
{
    Inside inside;
}

alias ShadeBundle = Bundle{Shade};

// --- Public API ---

fn void an_asset_has_the_trait_of_its_meta_file() @test
{
    @with_trait(`{ "strength": 5, "name": "pine" }`; assets::Registry* registry, Machine* machine)
    {
        Scent* scent = registry.try_get_trait(FIRST, Scent)!!; // The asset has no user.

        test::eq(scent.strength, 5);
        test::eq(scent.name, "pine");
        test::eq(registry.try_get_trait(FIRST, Scent)!! == scent, true);
    };
}

fn void an_asset_keeps_its_traits_apart() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        registry.register_trait(assets::trait_type{Shade}());
        Scent* scent = registry.try_get_trait(FIRST, Scent)!!;
        test::@error(registry.try_get_trait(FIRST, Shade), NOT_FOUND);

        registry.add_trait(FIRST, Shade).depth = 7;

        test::eq(registry.try_get_trait(FIRST, Shade)!!.depth, 7);
        test::eq(scent.strength, 5);
    };
}

fn void a_meta_file_names_a_generic_trait_with_its_parameter() @test
{
    FakeFile[*] files = {
        FIRST_FILE,
        { "first.txt.meta", `{ "id": 1, "Bundle{Shade}": { "inside": { "depth": 4 } } }` }
    };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_trait(assets::trait_type{ShadeBundle}());

        test::eq(registry.try_get_trait(FIRST, ShadeBundle)!!.inside.depth, 4);
    };
}

fn void an_asset_with_no_trait_has_none_and_no_error() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_trait(assets::trait_type{Scent}());

        for (int i; i < 2; i++) test::@error(registry.try_get_trait(FIRST, Scent), NOT_FOUND);
        test::@error(registry.try_get_trait(SECOND, Scent), NOT_FOUND);

        test::eq(machine.heard.count("first.txt"), 0);
    };
}

fn void a_trait_type_that_is_not_registered_gives_no_trait() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        registry.try_get_trait(FIRST, Scent)!!;

        registry.unregister_trait(assets::trait_type{Scent}());

        test::@error(registry.try_get_trait(FIRST, Scent), NOT_FOUND);
    };
}

fn void a_trait_type_that_comes_late_gives_its_traits() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        registry.unregister_trait(assets::trait_type{Scent}());
        test::@error(registry.try_get_trait(FIRST, Scent), NOT_FOUND);

        registry.register_trait(assets::trait_type{Scent}());

        test::eq(registry.try_get_trait(FIRST, Scent)!!.strength, 5);
    };
}

fn void a_field_that_the_meta_file_leaves_out_has_its_default() @test
{
    @with_trait(`{ "name": "pine" }`; assets::Registry* registry, Machine* machine)
    {
        Scent defaults = { .strength = 3 };
        registry.unregister_trait(assets::trait_type{Scent}());
        registry.register_trait(assets::trait_type{Scent}(&defaults));

        test::eq(registry.try_get_trait(FIRST, Scent)!!.strength, 3);
    };
}

fn void a_wrong_trait_gets_one_line_in_the_log() @test
{
    String[*] wrong = { `{ "strength": "much" }`, `{ "name": "pine", "strength": -1 }` };
    foreach (trait : wrong)
    {
        @with_trait(trait; assets::Registry* registry, Machine* machine)
        {
            for (int i; i < 2; i++) test::eq(@ok(registry.try_get_trait(FIRST, Scent)), false);

            test::eq(machine.heard.count("'Assets/first.txt' has a wrong trait 'Scent'"), 1);
        };
    }
}

fn void a_wrong_trait_gives_its_own_fault_each_time() @test
{
    @with_trait(`{ "strength": -1 }`; assets::Registry* registry, Machine* machine)
    {
        for (int i; i < 2; i++) test::@error(registry.try_get_trait(FIRST, Scent), TOO_WEAK);
    };
}

fn void a_trait_type_with_the_name_of_another_is_refused() @test
{
    @with_trait(`{}`; assets::Registry* registry, Machine* machine)
    {
        test::eq(registry.register_trait(assets::trait_type{other::Scent}()), false);

        test::eq(machine.heard.count("The trait 'Scent' is not registered: a different type has its name."), 1);
        test::@error(registry.try_get_trait(FIRST, other::Scent), NOT_FOUND);
        test::eq(registry.register_trait(assets::trait_type{Scent}()), true); // A gem that loads again.
    };
}

fn void a_trait_type_with_the_type_id_of_another_is_refused() @test
{
    @with_trait(`{}`; assets::Registry* registry, Machine* machine)
    {
        assets::TraitType type = assets::trait_type{Scent}();
        type.name = "Smell";

        test::eq(registry.register_trait(type), false);

        test::eq(machine.heard.count("The trait 'Smell' is not registered: a different type has its type id."), 1);
    };
}

fn void a_change_of_the_meta_file_changes_the_trait() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        registry.try_get_trait(FIRST, Scent)!!;
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;

        registry.reload("Assets/first.txt.meta");

        test::eq(registry.try_get_trait(FIRST, Scent)!!.strength, 6);
    };
}

fn void an_asset_whose_file_is_gone_has_no_trait() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        registry.try_get_trait(FIRST, Scent)!!;

        registry.unregister("Assets/first.txt");

        test::eq(@ok(registry.try_get_trait(FIRST, Scent)), false);
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;
        registry.register("Assets/first.txt");
        test::eq(registry.try_get_trait(FIRST, Scent)!!.strength, 6);
    };
}

fn void a_baker_can_read_the_trait() @test
{
    @with_trait(`{ "name": "pine" }`; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::serializer{Note}({ "note" }, &try_load_note, &unload_note));
        registry.register_baker(assets::baker{Note}(&try_add_scent));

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
        registry.try_get_trait(FIRST, Scent)!!;
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;

        assets::try_reload(registry, FIRST)!!;

        test::eq(registry.try_get_trait(FIRST, Scent)!!.strength, 6);
    };
}

fn void a_bake_with_a_wrong_trait_names_the_trait_in_the_log() @test
{
    @with_trait(`{ "strength": "much" }`; assets::Registry* registry, Machine* machine)
    {
        registry.register_serializer(assets::serializer{Note}({ "note" }, &try_load_note, &unload_note));
        registry.register_baker(assets::baker{Note}(&try_add_scent));

        test::@error(assets::try_load(registry, FIRST), assets::NOT_LOADED);

        test::eq(machine.heard.count("'Assets/first.txt' has a wrong trait 'Scent': "), 1);
    };
}

<* The watch gives a change only after the file is quiet, so an asset can load before. *>
fn void a_load_reads_the_trait_again() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        registry.try_get_trait(FIRST, Scent)!!;
        machine.files[1].text = `{ "id": 1, "Scent": { "strength": 6 } }`;

        assets::try_load(registry, FIRST)!!;

        test::eq(registry.try_get_trait(FIRST, Scent)!!.strength, 6);
    };
}

fn void add_trait_gives_a_new_one_with_the_defaults() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        Scent defaults = { .strength = 3 };
        registry.register_trait(assets::trait_type{Scent}(&defaults));

        Scent* scent = registry.add_trait(FIRST, Scent);

        test::eq(scent.strength, 3);
        test::eq(registry.try_get_trait(FIRST, Scent)!! == scent, true);
    };
}

fn void add_trait_gives_the_one_that_is_there() @test
{
    @with_trait(`{ "strength": 5 }`; assets::Registry* registry, Machine* machine)
    {
        test::eq(registry.add_trait(FIRST, Scent).strength, 5);
    };
}

fn void add_trait_says_that_there_is_no_such_asset_or_type() @test
{
    @with_trait(`{}`; assets::Registry* registry, Machine* machine)
    {
        test::eq(registry.add_trait(SECOND, Scent) == null, true);
        test::eq(registry.add_trait(FIRST, Tint) == null, true);

        test::eq(machine.heard.count("gets no trait"), 2);
    };
}

fn void an_added_trait_goes_when_the_asset_loads() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_trait(assets::trait_type{Scent}());
        registry.add_trait(FIRST, Scent);

        assets::try_load(registry, FIRST)!!;

        test::@error(registry.try_get_trait(FIRST, Scent), NOT_FOUND);
    };
}

// --- Private API ---

<*
 @param [&in] self
 @return? TOO_WEAK
*>
fn void? Scent.try_check(&self)
{
    if (self.strength < 0) return TOO_WEAK~;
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
 @param [&inout] bake
 @param [&inout] note
*>
fn void? try_add_scent(assets::Bake* bake, Note* note)
{
    assets::Registry* registry = bake.source.registry;
    Scent* scent = registry.try_get_trait((assets::Handle{Note}){ bake.source.id }, Scent)!;
    note.text.free(registry.allocator);
    note.text = scent.name.copy(registry.allocator);
}

module magic::tests::assets::other;

struct Scent
{
    int strength;
}
