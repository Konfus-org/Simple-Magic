<* Tests of the files that a loader prepares: in the build, and when an app loads one that the build did not. *>
module magic::tests::assets;
import magic;

// --- Constants and faults ---

const FakeFile PREPARED_FIRST = { "first.txt", "\0magic prepared\nmade: one" };

// --- Public API ---

fn void try_prepare_gives_the_data_after_the_mark() @test
{
    @with_preparer({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        char[] made = registry.try_prepare(tmem, "Assets/first.txt")!!;

        test::eq((String)made, PREPARED_FIRST.text);
        test::eq(assets::is_prepared(made), true);
    };
}

fn void a_file_with_a_mistake_is_not_prepared() @test
{
    @with_preparer({ { "first.txt", "bad" }, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        test::@error(registry.try_prepare(tmem, "Assets/first.txt"), assets::NOT_PREPARED);

        test::eq(machine.heard.count("Assets/first.txt:1: It is bad."), 1);
        test::eq(machine.heard.count("'Assets/first.txt' is not prepared"), 1);
    };
}

fn void a_file_that_does_not_read_is_not_prepared() @test
{
    @with_preparer({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        machine.file_stamps[0] = 0;

        test::@error(registry.try_prepare(tmem, "Assets/first.txt"), assets::NOT_PREPARED);

        test::eq(machine.heard.count("did not read"), 1);
    };
}

fn void only_an_asset_whose_loader_prepares_can_be_prepared() @test
{
    FakeFile[*] files = { FIRST_FILE, FIRST_META, PAGE_FILE, PAGE_META, { "loose.txt", "two" } };
    @with_preparer(files[..]; assets::Registry* registry, Machine* machine)
    {
        test::eq(registry.can_prepare("Assets/first.txt"), true);
        test::eq(registry.can_prepare("Assets/deep/a.page"), false);
        test::eq(registry.can_prepare("Assets/loose.txt"), false);
        test::@error(registry.try_prepare(tmem, "Assets/deep/a.page"), assets::NOT_PREPARED);
    };
}

fn void the_loader_that_loads_a_file_says_if_it_can_be_prepared() @test
{
    @with_preparer({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        registry.register_loader(note_loader());

        test::eq(registry.can_prepare("Assets/first.txt"), false);
    };
}

fn void a_loader_of_a_different_type_does_not_prepare_the_file() @test
{
    FakeFile[*] files = { FIRST_FILE, { "first.txt.meta", `{ "id": 1, "type": "Page" }` } };
    @with_preparer(files[..]; assets::Registry* registry, Machine* machine)
    {
        test::eq(registry.can_prepare("Assets/first.txt"), false);
    };
}

fn void a_prepared_file_loads_as_the_build_made_it() @test
{
    FakeFile[*] files = { { "first.txt", "\0magic prepared\nbad" }, FIRST_META };
    @with_preparer(files[..]; assets::Registry* registry, Machine* machine)
    {
        test::eq(assets::try_load(registry, FIRST)!!.text, "bad"); // A second time would find the mistake.
    };
}

fn void a_file_that_the_build_did_not_prepare_is_prepared_when_it_loads() @test
{
    @with_preparer({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        test::eq(assets::try_load(registry, FIRST)!!.text, "made: one");
    };
}

fn void an_asset_stays_when_its_new_file_has_a_mistake() @test
{
    @with_preparer({ PREPARED_FIRST, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        assets::try_load(registry, FIRST)!!;
        machine.files[0].text = "bad";
        registry.reload("Assets/first.txt");
        test::eq(text_of(registry, FIRST), "made: one");

        machine.files[0].text = "two";
        registry.reload("Assets/first.txt");

        test::eq(text_of(registry, FIRST), "made: two");
    };
}

fn void a_loader_that_prepares_nothing_gets_the_file_with_the_mark() @test
{
    @with_assets({ PREPARED_FIRST, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        test::eq(assets::try_load(registry, FIRST)!!.text, PREPARED_FIRST.text);
    };
}

fn void two_loaders_that_prepare_in_different_ways_are_not_the_same() @test
{
    @with_preparer({ FIRST_FILE, FIRST_META }; assets::Registry* registry, Machine* machine)
    {
        registry.unregister_loader(note_loader()); // The one of `@with_assets`.

        test::eq(registry.can_prepare("Assets/first.txt"), true);
    };
}

fn void a_file_that_is_shorter_than_the_mark_is_not_prepared() @test
{
    test::eq(assets::is_prepared("\0magic"), false);
    test::eq(assets::is_prepared(""), false);
    test::eq(assets::is_prepared(assets::PREPARED_MARK[..]), true);
}

// --- Private API ---

<* Runs the body as `@with_assets` does, with a loader that prepares the notes. *>
macro @with_preparer(FakeFile[] files; @body(assets::Registry* registry, Machine* machine))
{
    @with_assets(files; assets::Registry* registry, Machine* machine)
    {
        registry.register_loader(assets::loader{Note}({ "txt" }, &try_load_note, &unload_note, &try_prepare_note));
        @body(registry, machine);
    };
}

<*
 The text `bad` has a mistake.

 @param [&in] source
*>
fn char[]? try_prepare_note(assets::Source* source, Allocator allocator)
{
    if ((String)source.data == "bad")
    {
        source.registry.log.error("%s:1: It is bad.", source.path);
        return NOT_FOUND~;
    }
    return (char[])string::format(allocator, "made: %s", (String)source.data);
}
