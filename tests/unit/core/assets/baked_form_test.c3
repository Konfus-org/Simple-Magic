<* Tests of the baked form of a type with no form of its own, and of the steps of its bake. *>
module magic::tests::assets::baked_form;
import magic;

// --- Constants and faults ---

const assets::Handle{Tree} TREE @private = { 1 };

const assets::Handle{assets::Texture} BARK @private = { 2 };

// --- Types ---

enum Season
{
    SUMMER,
    WINTER,
}

struct Branch
{
    String name;
    float[] lengths;
    bool is_dry;
}

<* An asset with a field of each kind that the baked form has. *>
struct Tree
{
    int age;
    Season season;
    maths::Vector3 place;
    String name;
    Branch[] branches;
    Branch[2] roots;
    assets::Handle{assets::Texture} bark;
}

// --- Public API ---

fn void a_baked_asset_has_each_field_of_its_file() @test
{
    @with_tree(; assets::Registry* registry)
    {
        Tree* tree = assets::try_load(registry, TREE)!!;

        test::eq(tree.age, -7);
        test::eq(tree.season, Season.WINTER);
        test::eq(tree.place, (maths::Vector3){ 1, 2, 3 });
        test::eq(tree.name, "oak");
        test::eq(tree.branches.len, 2);
        test::eq(tree.branches[0].name, "low");
        test::eq(tree.branches[0].lengths.len, 2);
        test::eq(tree.branches[0].lengths[1], 2.5f);
        test::eq(tree.branches[1].name, "");
        test::eq(tree.branches[1].is_dry, true);
        test::eq(tree.roots[1].name, "deep");
        test::eq(tree.bark.id, BARK.id);
    };
}

fn void a_baked_asset_is_a_user_of_its_handles_until_it_unloads() @test
{
    @with_tree(; assets::Registry* registry)
    {
        assets::try_load(registry, TREE)!!;
        assets::try_get(registry, BARK)!!;

        assets::unload(registry, TREE);

        test::@error(assets::try_get(registry, BARK), assets::NOT_LOADED);
    };
}

fn void a_baked_asset_that_fails_its_check_does_not_load() @test => @pool()
{
    @with_tree(; assets::Registry* registry)
    {
        assets::Source source = { .registry = registry };
        uint[3] indices = { 0, 1, 2 };
        assets::Mesh[1] meshes = { { .indices = &indices } };
        source.data = assets::bake{assets::Model}(&source, tmem, &&(assets::Model){ .meshes = &meshes })!!;
        assets::Loader loader = assets::baked_loader{assets::Model}({ "rock" }, &try_bake_tree);
        assets::Model model;

        test::@error(loader.load(&source, &model), assets::BAD_MESH);

        test::eq(model.meshes.len, 0);
    };
}

<* The registry stops the app if a load that failed keeps memory. *>
fn void baked_data_that_stops_early_does_not_load() @test => @pool()
{
    @with_tree(; assets::Registry* registry)
    {
        assets::Source source = { .registry = registry };
        char[] whole = try_bake_tree(&source, tmem)!!;
        assets::Loader loader = tree_loader();
        for (sz size; size < whole.len; size++)
        {
            source.data = whole[:size];
            Tree tree;

            test::@error(loader.load(&source, &tree), assets::BAD_BAKED_DATA);

            test::eq(tree.branches.len, 0);
        }
    };
}

<* If the count came first to an allocation, it would want more memory than there is. *>
fn void baked_data_with_a_count_that_is_too_large_does_not_load() @test
{
    @with_tree(; assets::Registry* registry)
    {
        char[4] count = { 0xFF, 0xFF, 0xFF, 0xFF };
        assets::Source source = { .registry = registry, .data = &count };
        assets::Loader loader = assets::baked_loader{assets::Model}({ "rock" }, &try_bake_tree);
        assets::Model model;

        test::@error(loader.load(&source, &model), assets::BAD_BAKED_DATA);
    };
}

fn void a_loader_has_a_new_version_for_new_fields_and_for_a_new_bake() @test
{
    ulong version = tree_loader().bake_version;

    test::ne(version, 0UL);
    test::ne(assets::baked_loader{Tree}({ "tree" }, &try_bake_tree, 1).bake_version, version);
    test::ne(assets::baked_loader{Branch}({ "tree" }, &try_bake_tree).bake_version, version);
}

<* The baked form has the place of an enum value, so a new order would give an old file a different value. *>
fn void a_loader_has_a_new_version_for_a_new_order_of_an_enum() @test
{
    ulong version = assets::baked_loader{early::Lamp}({ "lamp" }, &try_bake_tree).bake_version;
    test::ne(assets::baked_loader{late::Lamp}({ "lamp" }, &try_bake_tree).bake_version, version);
}

fn void each_step_of_the_type_runs_in_the_order_of_the_registration() @test
{
    @with_tree(; assets::Registry* registry)
    {
        registry.register_bake_step(assets::bake_step{Tree}(&try_double));
        registry.register_bake_step(assets::bake_step{Tree}(&try_add_one));
        registry.register_bake_step(assets::bake_step{Branch}(&try_fail));

        test::eq(assets::try_load(registry, TREE)!!.age, -13);
    };
}

fn void a_step_can_add_a_slice() @test
{
    @with_tree(; assets::Registry* registry)
    {
        registry.register_bake_step(assets::bake_step{Tree}(&try_add_branches));

        Tree* tree = assets::try_load(registry, TREE)!!;

        test::eq(tree.branches.len, 3);
        test::eq(tree.branches[2].name, "new");
    };
}

fn void a_step_that_is_gone_does_not_run() @test
{
    @with_tree(; assets::Registry* registry)
    {
        registry.register_bake_step(assets::bake_step{Tree}(&try_double));
        registry.register_bake_step(assets::bake_step{Tree}(&try_add_one));

        registry.unregister_bake_step(assets::bake_step{Tree}(&try_double));

        test::eq(assets::try_load(registry, TREE)!!.age, -6);
    };
}

fn void a_step_with_a_fault_bakes_no_asset() @test
{
    @with_tree(; assets::Registry* registry)
    {
        registry.register_bake_step(assets::bake_step{Tree}(fn(source, allocator, tree) => assets::BAD_MESH~));

        test::@error(assets::try_load(registry, TREE), assets::NOT_LOADED);
    };
}

// --- Private API ---

<* Runs the body with the registry of an app that has one tree and its texture. The app stops if they keep memory. *>
macro @with_tree(; @body(assets::Registry* registry))
{
    FakeFile[*] files = {
        { "a.tree", "oak" },
        { "a.tree.meta", `{ "id": 1 }` },
        { "b.texture", `{ "width": 1, "height": 1 }` },
        { "b.texture.meta", `{ "id": 2 }` },
    };
    support::@with_app(files: files[..]; app::Application* app, Machine* machine)
    {
        app.assets.register_loader(tree_loader());
        @body(&app.assets);
    };
}

fn assets::Loader tree_loader() => assets::baked_loader{Tree}({ "tree" }, &try_bake_tree);

<* @param [&in] source *>
fn char[]? try_bake_tree(assets::Source* source, Allocator allocator)
{
    float[2] lengths = { 1.5, 2.5 };
    Branch[2] branches = { { .name = "low", .lengths = &lengths }, { .is_dry = true } };
    Tree tree = {
        .age = -7,
        .season = WINTER,
        .place = { 1, 2, 3 },
        .name = "oak",
        .branches = &branches,
        .bark = BARK,
    };
    tree.roots[1].name = "deep";
    return assets::bake{Tree}(source, allocator, &tree);
}

<*
 @param [&in] source
 @param [&inout] tree
*>
fn void? try_double(assets::Source* source, Allocator allocator, Tree* tree)
{
    tree.age *= 2;
}

<*
 @param [&in] source
 @param [&inout] tree
*>
fn void? try_add_one(assets::Source* source, Allocator allocator, Tree* tree)
{
    tree.age++;
}

<*
 @param [&in] source
 @param [&inout] branch
*>
fn void? try_fail(assets::Source* source, Allocator allocator, Branch* branch) => NOT_FOUND~;

<*
 @param [&in] source
 @param [&inout] tree
*>
fn void? try_add_branches(assets::Source* source, Allocator allocator, Tree* tree)
{
    Branch[] more = alloc::new_array(allocator, Branch, tree.branches.len + 1);
    more[:tree.branches.len] = tree.branches[..];
    more[^1].name = "new".copy(allocator);
    tree.branches = more;
}

module magic::tests::assets::baked_form::early;

enum Light
{
    DAY,
    NIGHT,
}

struct Lamp
{
    Light light;
}

module magic::tests::assets::baked_form::late;

enum Light
{
    NIGHT,
    DAY,
}

struct Lamp
{
    Light light;
}
