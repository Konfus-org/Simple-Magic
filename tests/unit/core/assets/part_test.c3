<* Tests of the parts of an asset: which ones it has, and when they load again. *>
module magic::tests::assets;
import magic, magic::tests::assets::other;

// --- Public API ---

fn void a_part_is_an_asset_of_its_own() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note} first = assets::part(registry, FIRST, 1);
        assets::Handle{Note} second = assets::part(registry, FIRST, 2);

        test::eq(assets::try_load(registry, second)!!.text, "two");

        test::eq(assets::try_load(registry, first)!!.text, "one");
        test::eq(text_of(registry, FIRST), ""); // No user of the whole asset.
        assets::unload(registry, second);
        test::eq(text_of(registry, second), "");
        test::eq(text_of(registry, first), "one");
    };
}

fn void the_handle_of_a_part_stays_the_same() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note} first = assets::part(registry, FIRST, 1);

        test::eq(assets::part(registry, FIRST, 1).id, first.id);
        test::eq(assets::part(registry, first, 1).id, first.id);
        test::ne(assets::part(registry, FIRST, 2).id, first.id);
        test::eq(assets::part(registry, first, 0).id, FIRST.id);
        test::eq(first.has_failed(), false);
    };
}

fn void a_part_knows_its_whole_asset() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        test::eq(assets::whole(registry, assets::part(registry, FIRST, 2)).id, FIRST.id);
        test::eq(assets::whole(registry, FIRST).id, FIRST.id);
        test::eq(assets::whole(registry, SECOND).id, SECOND.id); // There is no such asset.
    };
}

fn void an_asset_that_is_not_there_has_no_part() @test
{
    @with_parts("one"; assets::Registry* registry, Machine* machine)
    {
        test::eq(assets::part(registry, SECOND, 1).id, 0UL);
    };
}

fn void a_part_that_the_file_does_not_have_does_not_load() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        test::@error(assets::try_load(registry, assets::part(registry, FIRST, 3)), assets::NOT_LOADED);

        test::eq(machine.heard.count("'Assets/first.txt' did not load: assets::BAD_BAKED_DATA."), 1);
    };
}

fn void an_asset_that_does_not_bake_has_no_part() @test
{
    @with_assets({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        test::@error(assets::try_load(registry, assets::part(registry, FIRST, 1)), assets::NOT_LOADED);
    };
}

fn void the_parts_of_each_step_come_after_the_ones_before() @test
{
    @with_parts("one"; assets::Registry* registry, Machine* machine)
    {
        registry.register_bake_step(assets::bake_step{Note}(&try_split));

        test::eq(assets::try_load(registry, assets::part(registry, FIRST, 2))!!.text, "one");
    };
}

fn void a_change_of_the_file_changes_its_parts() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note} second = assets::part(registry, FIRST, 2);
        assets::try_load(registry, FIRST)!!;
        assets::try_load(registry, second)!!;
        machine.files[0].text = "six ten";

        registry.reload("Assets/first.txt");

        test::eq(text_of(registry, FIRST), "six ten");
        test::eq(text_of(registry, second), "ten");
    };
}

fn void a_change_of_a_file_loads_no_part_of_a_different_one_again() @test
{
    FakeFile[*] files = {
        { "first.txt", "one" }, FIRST_META, { "second.txt", "two" }, { "second.txt.meta", `{ "id": 2 }` }
    };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_loader(assets::baked_loader{Note}({ "txt" }, &try_read_note));
        registry.register_bake_step(assets::bake_step{Note}(&try_split));
        assets::Handle{Note} part = assets::part(registry, SECOND, 1);
        assets::try_load(registry, part)!!;
        ulong version = assets::try_version(registry, part)!!;

        registry.reload("Assets/first.txt");

        test::eq(assets::try_version(registry, part)!!, version);
    };
}

<* A part has the path of its asset, so a search by the path must not find the part. *>
fn void an_asset_with_many_parts_still_changes_with_its_file() @test
{
    @with_parts("one"; assets::Registry* registry, Machine* machine)
    {
        for (uint i = 1; i < 40; i++) assets::part(registry, FIRST, i);
        assets::try_load(registry, FIRST)!!;
        machine.files[0].text = "two";

        registry.reload("Assets/first.txt");

        test::eq(text_of(registry, FIRST), "two");
    };
}

fn void a_part_that_the_new_file_does_not_have_is_gone_with_no_error() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::try_load(registry, FIRST)!!;
        assets::try_load(registry, assets::part(registry, FIRST, 2))!!;
        machine.files[0].text = "one";

        registry.reload("Assets/first.txt");

        test::eq(machine.heard.count("did not load"), 0);
        test::eq(text_of(registry, assets::part(registry, FIRST, 2)), "");
    };
}

fn void the_parts_stay_when_the_new_file_has_a_mistake() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::try_load(registry, FIRST)!!;
        assets::try_load(registry, assets::part(registry, FIRST, 2))!!;
        machine.files[0].text = "bad";

        registry.reload("Assets/first.txt");

        test::eq(text_of(registry, assets::part(registry, FIRST, 2)), "two");
        test::eq(machine.heard.count("It is bad."), 1);
    };
}

fn void a_part_goes_and_comes_back_with_the_file() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note} second = assets::part(registry, FIRST, 2);
        assets::try_load(registry, second)!!;

        registry.unregister("Assets/first.txt");
        test::eq(text_of(registry, second), "");

        registry.register("Assets/first.txt");
        test::eq(text_of(registry, second), "two");
    };
}

fn void a_part_of_a_file_that_is_gone_loads_when_the_file_is_back() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        registry.unregister("Assets/first.txt");
        assets::Handle{Note} second = assets::part(registry, FIRST, 2);
        test::@error(assets::try_load(registry, second), assets::NOT_LOADED);

        registry.register("Assets/first.txt");

        test::eq(assets::try_load(registry, second)!!.text, "two");
    };
}

fn void bake_all_bakes_a_file_with_parts_one_time() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::part(registry, FIRST, 1);

        test::eq(registry.bake_all("Assets"), true);

        test::eq(machine.heard.count("Baking 'Assets/first.txt'."), 1);
    };
}

fn void a_part_stays_after_a_mistake_when_only_the_part_has_a_user() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note} second = assets::part(registry, FIRST, 2);
        assets::try_load(registry, second)!!;
        machine.files[0].text = "bad";

        registry.reload("Assets/first.txt");
        test::eq(text_of(registry, second), "two");

        machine.files[0].text = "six ten";
        registry.reload("Assets/first.txt");
        test::eq(text_of(registry, second), "ten");
    };
}

fn void try_reload_changes_the_parts_too() @test
{
    @with_parts("one two"; assets::Registry* registry, Machine* machine)
    {
        assets::Handle{Note} second = assets::part(registry, FIRST, 2);
        assets::try_load(registry, FIRST)!!;
        assets::try_load(registry, second)!!;
        machine.files[0].text = "six ten";

        assets::try_reload(registry, FIRST)!!;

        test::eq(text_of(registry, second), "ten");
    };
}

fn void a_part_of_a_file_with_a_different_type_is_gone() @test
{
    bool[*] has_user_cases = { false, true }; // Of the whole asset.
    foreach (has_user : has_user_cases)
    {
        @with_parts("one two"; assets::Registry* registry, Machine* machine)
        {
            assets::Handle{Note} second = assets::part(registry, FIRST, 2);
            assets::try_load(registry, second)!!;
            if (has_user) assets::try_load(registry, FIRST)!!;
            machine.files[1].text = `{ "id": 1, "type": "Page" }`;

            registry.reload("Assets/first.txt.meta");

            test::eq(text_of(registry, second), "");
        };
    }
}

fn void a_part_changes_when_a_loader_of_a_different_type_reads_the_extension() @test
{
    FakeFile[*] files = { { "first.txt", "one two" }, { "first.txt.meta", `{ "id": 1 }` } };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_loader(assets::baked_loader{Note}({ "txt" }, &try_read_note));
        registry.register_bake_step(assets::bake_step{Note}(&try_split));
        registry.register_loader(assets::loader{other::Note}({ "txt" }, &try_load_other));
        assets::Handle{Note} second = assets::part(registry, FIRST, 2);
        assets::try_load(registry, second)!!;
        machine.files[0].text = "six ten";

        registry.reload("Assets/first.txt");

        test::eq(text_of(registry, second), "ten");
    };
}

// --- Private API ---

<* Runs the body with a note that has `text`, and with each word of the note as a part. *>
macro @with_parts(String text; @body(assets::Registry* registry, Machine* machine))
{
    FakeFile[*] files = { { "first.txt", text }, FIRST_META };
    @with_assets(files[..]; assets::Registry* registry, Machine* machine)
    {
        registry.register_loader(assets::baked_loader{Note}({ "txt" }, &try_read_note));
        registry.register_bake_step(assets::bake_step{Note}(&try_split));
        @body(registry, machine);
    };
}

<*
 The text `bad` has a mistake.

 @param [&in] source
 @param [&inout] note
*>
fn void? try_read_note(assets::Source* source, Note* note)
{
    if ((String)source.data == "bad")
    {
        source.registry.log.error("It is bad.");
        return NOT_FOUND~;
    }
    note.text = ((String)source.data).copy(source.registry.allocator);
}

<*
 @param [&in] source
 @param [&in] note
*>
fn Note[]? try_split(assets::Source* source, Note* note) => @pool()
{
    Allocator allocator = source.registry.allocator;
    String[] words = note.text.tsplit(" ");
    Note[] parts = alloc::new_array(allocator, Note, words.len);
    foreach (i, word : words) parts[i].text = word.copy(allocator);
    return parts;
}
