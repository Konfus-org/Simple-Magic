<* Tests of the gem that streams the world: which domains it loads around the camera, and when they go. *>
module magic::tests::gems::world_streaming;
import magic, magic::ecs::components, magic::tests::ecs::domains, world_streaming;

// --- Constants and faults ---

const String STREAMING_FILE = "world_streaming" +++ platform::LIBRARY_EXT;

const FakeLibrary STREAMING = { .file = STREAMING_FILE, .describe = &world_streaming::describe, .stamp = 1 };

// --- Public API ---

fn void a_domain_loads_when_the_camera_is_near() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);

        app.gems.update_gems();
        app.gems.update_gems();
        app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 7), 0UL);
        test::ne((ulong)domains::marked(world, 8), 0UL);
        test::eq((ulong)domains::marked(world, 10), 0UL);
    };
}

fn void one_update_loads_the_nearest_domain_only() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);

        app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 7), 0UL);
        test::eq((ulong)domains::marked(world, 8), 0UL);
    };
}

fn void a_domain_starts_at_the_corner_of_its_chunk() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 15);

        app.gems.update_gems();

        ecs::Entity made = domains::marked(world, 8);
        test::eq(world.get(made, components::Transform).position, (maths::Vector3){ 11, 2, 3 });
    };
}

fn void a_domain_unloads_when_the_camera_is_far() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = add_camera(world, 5);
        app.gems.update_gems();

        // Farther than the distance to load, and then farther than the distance to unload.
        world.get(camera, components::Transform).position.x = 19;
        app.gems.update_gems();
        test::ne((ulong)domains::marked(world, 7), 0UL);
        world.get(camera, components::Transform).position.x = 21;
        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 7), 0UL);
    };
}

fn void each_camera_of_a_player_loads_the_domains_near_it() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_chunk(world, domains::SECOND, 500);
        add_camera(world, -5);
        ecs::Entity second = add_camera(world, 505);

        app.gems.update_gems();
        app.gems.update_gems();
        test::ne((ulong)domains::marked(world, 7), 0UL);
        test::ne((ulong)domains::marked(world, 8), 0UL);

        world.delete(second);
        app.gems.update_gems();
        test::ne((ulong)domains::marked(world, 7), 0UL);
        test::eq((ulong)domains::marked(world, 8), 0UL);
    };
}

fn void the_domain_nearest_to_any_player_loads_first() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_chunk(world, domains::SECOND, 500);
        add_camera(world, -5);
        add_camera(world, 505);

        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 7), 0UL);
        test::ne((ulong)domains::marked(world, 8), 0UL);
    };
}

fn void a_camera_with_no_tag_loads_nothing() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        world.remove_tag(add_camera(world, 5), "player");
        add_camera(world, 5000);

        app.gems.update_gems();

        test::eq(world.domains.len(), 0);
        test::eq(machine.heard.problems, 0);
    };
}

fn void a_player_whose_camera_draws_into_a_texture_loads_domains() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = add_camera(world, 5);
        world.get(camera, components::Camera).target = { 9 };

        app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 7), 0UL);
    };
}

fn void a_world_with_no_camera_of_a_player_gets_one_warning() @test
{
    const String WARNING = "because no camera that can see has the tag 'player'";
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = add_camera(world, 5);
        world.remove_tag(camera, "player");
        for (usz i; i < 3; i++) app.gems.update_gems();
        test::eq(machine.heard.count(WARNING), 1);

        world.add_tag(camera, "player");
        app.gems.update_gems();
        world.remove_tag(camera, "player");
        for (usz i; i < 3; i++) app.gems.update_gems();

        test::eq(machine.heard.count(WARNING), 2);
    };
}

fn void a_chunk_that_goes_gives_no_second_warning() @test
{
    const String WARNING = "because no camera that can see has the tag 'player'";
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity chunk = add_chunk(world, domains::SECOND, 500);
        ecs::Entity camera = add_camera(world, 505);
        app.gems.update_gems();
        world.delete(camera);
        app.gems.update_gems();
        test::eq(machine.heard.count(WARNING), 1);

        world.delete(chunk);
        for (usz i; i < 3; i++) app.gems.update_gems();

        test::eq(world.domains.len(), 0);
        test::eq(machine.heard.count(WARNING), 1);
    };
}

fn void a_level_that_goes_with_its_player_gives_no_warning() @test
{
    domains::@with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.libraries[0] = STREAMING;
        test::eq(@ok(app.gems.try_load(app, "Gems/" +++ STREAMING_FILE)), true);
        machine.files[0].text = `{ "entities": [
            { "Transform": {}, "Camera": {}, "tags": ["player"] }, { "Transform": {}, "Chunk": { "domain": 8 } }] }`;
        machine.files[2].text = `{ "entities": [{ "Transform": {}, "Chunk": { "domain": 9 } }] }`;
        ecs::LoadedDomain level = world.try_load(domains::FIRST) ?? 0;
        for (usz i; i < 3; i++) app.gems.update_gems();
        sz problems = machine.heard.problems;

        world.unload(level);
        for (usz i; i < 4; i++) app.gems.update_gems();

        test::eq(world.domains.len(), 0);
        test::eq(machine.heard.problems, problems);
    };
}

fn void a_world_with_no_chunk_needs_no_camera_of_a_player() @test
{
    domains::@with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.libraries[0] = STREAMING;
        test::eq(@ok(app.gems.try_load(app, "Gems/" +++ STREAMING_FILE)), true);

        app.gems.update_gems();

        test::eq(machine.heard.problems, 0);
    };
}

fn void nothing_loads_with_no_camera() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 7), 0UL);
    };
}

fn void the_domains_go_with_a_level_that_had_the_only_camera() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [
            { "Transform": {}, "Camera": {}, "tags": ["player"] }, { "Transform": {}, "Chunk": { "domain": 8 } }] }`;
        ecs::LoadedDomain level = world.try_load(domains::FIRST, { 0, 0, 5000 }) ?? 0;
        app.gems.update_gems();
        test::ne((ulong)domains::marked(world, 8), 0UL);

        world.unload(level);
        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 8), 0UL);
    };
}

fn void the_domains_stay_while_there_is_no_camera() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = add_camera(world, 5);
        app.gems.update_gems();

        world.delete(camera);
        app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 7), 0UL);
    };
}

fn void a_chunk_of_a_domain_that_goes_does_not_load() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [
            { "Transform": {}, "Chunk": { "domain": 8, "size": 10, "distance": 1000 } }] }`;
        add_chunk(world, domains::FIRST, 500);
        ecs::Entity camera = add_camera(world, 505);
        app.gems.update_gems();

        world.get(camera, components::Transform).position.x = 600;
        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 8), 0UL);
    };
}

fn void a_domain_with_a_chunk_of_itself_loads_one_time() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [{ "Transform": {}, "Chunk": { "domain": 7, "size": 10 } }] }`;
        add_camera(world, -50);
        add_chunk(world, domains::FIRST, -55);

        for (usz i; i < 5; i++) app.gems.update_gems();

        test::eq(world.domains.len(), 1);
        test::eq(machine.heard.count("The domain 7 is not loaded two times"), 1);
    };
}

fn void a_second_chunk_of_a_domain_loads_when_the_first_one_is_gone() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity first = add_chunk(world, domains::SECOND, 500);
        add_camera(world, 505);
        app.gems.update_gems();
        add_chunk(world, domains::SECOND, 500);
        app.gems.update_gems();
        test::eq(world.domains.len(), 1);

        world.delete(first);
        for (usz i; i < 5; i++) app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 8), 0UL);
        test::eq(world.domains.len(), 1);
    };
}

fn void a_second_chunk_of_a_domain_loads_when_the_first_one_is_far() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_chunk(world, domains::SECOND, 500);
        ecs::Entity camera = add_camera(world, 505);
        app.gems.update_gems();
        world.get(add_chunk(world, domains::SECOND, 500), world_streaming::Chunk).distance = 100;
        app.gems.update_gems();

        world.get(camera, components::Transform).position.x = 540;
        for (usz i; i < 5; i++) app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 8), 0UL);
        test::eq(world.domains.len(), 1);
    };
}

fn void domains_that_name_each_other_go_with_the_first_chunk() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [{ "Transform": {}, "Chunk": { "domain": 8, "size": 10 } }] }`;
        machine.files[2].text = `{ "entities": [{ "Transform": {}, "Chunk": { "domain": 7, "size": 10 } }] }`;
        add_camera(world, 505);
        ecs::Entity first = add_chunk(world, domains::FIRST, 500);
        app.gems.update_gems();
        app.gems.update_gems();
        test::eq(world.domains.len(), 2);

        world.delete(first);
        for (usz i; i < 10; i++) app.gems.update_gems();

        test::eq(world.domains.len(), 0);
    };
}

fn void neighbours_that_name_each_other_load_one_time() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [
            { "Transform": { "position": [33.3, 0, 0] }, "Chunk": { "domain": 8, "size": 33.3, "distance": 100 } }] }`;
        machine.files[2].text = `{ "entities": [
            { "Transform": { "position": [-33.3, 0, 0] }, "Chunk": { "domain": 7, "size": 33.3, "distance": 100 } }] }`;
        add_camera(world, 510);
        add_chunk(world, domains::FIRST, 510.1);

        for (usz i; i < 5; i++) app.gems.update_gems();

        test::eq(world.domains.len(), 2);
    };
}

fn void one_domain_loads_at_two_places() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_chunk(world, domains::SECOND, 500);
        add_chunk(world, domains::SECOND, 510);
        add_camera(world, 510);

        for (usz i; i < 3; i++) app.gems.update_gems();

        test::eq(world.domains.len(), 2);
    };
}

fn void a_chunk_with_no_place_does_not_load() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_chunk(world, domains::SECOND, float::nan);
        add_camera(world, 505);

        app.gems.update_gems();

        test::eq(world.domains.len(), 0);
    };
}

fn void a_domain_that_the_game_loaded_does_not_load_two_times() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::eq(@ok(world.try_load(domains::SECOND, { 500, 0, 0 })), true);
        add_chunk(world, domains::SECOND, 500);
        add_camera(world, 505);

        for (usz i; i < 5; i++) app.gems.update_gems();

        test::eq(world.domains.len(), 1);
    };
}

fn void a_chunk_that_changes_loads_again() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity chunk = add_chunk(world, domains::SECOND, 500);
        add_camera(world, 505);
        app.gems.update_gems();

        world.get(chunk, components::Transform).position.x = 495;
        app.gems.update_gems();
        app.gems.update_gems();
        test::eq(world.get(domains::marked(world, 8), components::Transform).position.x, 496.0f);

        world.get(chunk, world_streaming::Chunk).domain = domains::THIRD;
        app.gems.update_gems();
        app.gems.update_gems();
        test::eq((ulong)domains::marked(world, 8), 0UL);
        test::ne((ulong)domains::marked(world, 10), 0UL);
    };
}

fn void nothing_loads_for_a_camera_with_no_place() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, float::nan);

        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 7), 0UL);
    };
}

fn void a_domain_that_does_not_load_is_tried_one_time() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_chunk(world, { 99 }, 0);
        add_camera(world, 5);

        for (usz i; i < 5; i++) app.gems.update_gems();

        test::eq(machine.heard.count("No asset has the id 99."), 1);
    };
}

fn void a_chunk_with_no_domain_gets_a_line_in_the_log() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_chunk(world, {}, 0);
        add_camera(world, 5);

        for (usz i; i < 5; i++) app.gems.update_gems();

        test::eq(machine.heard.count("names no domain"), 1);
    };
}

fn void a_domain_goes_with_the_entity_of_its_chunk() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity chunk = add_chunk(world, domains::THIRD, 0);
        add_camera(world, 5);
        for (usz i; i < 5; i++) app.gems.update_gems();
        test::ne((ulong)domains::marked(world, 10), 0UL);

        world.delete(chunk);
        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 10), 0UL);
    };
}

fn void a_domain_that_the_world_unloaded_comes_back() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);
        app.gems.update_gems();
        world.unload_all();

        app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 7), 0UL);
    };
}

fn void the_domains_go_with_the_gem() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);
        app.gems.update_gems();

        app.gems.unload(app.gems.find("world_streaming"));

        test::eq((ulong)domains::marked(world, 7), 0UL);
    };
}

fn void a_hot_reload_keeps_the_domains() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 5);
        app.gems.update_gems();
        ecs::Entity made = domains::marked(world, 7);

        (void)app.gems.find("world_streaming").try_reload();
        test::eq(app.state, app::State.RUNNING);
        app.gems.update_gems();

        test::eq((ulong)domains::marked(world, 7), (ulong)made);
        test::ne((ulong)domains::marked(world, 8), 0UL);
    };
}

fn void a_file_can_name_a_chunk() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.files[0].text = `{ "entities": [{ "Transform": {}, "Chunk": { "domain": 8 } }] }`;
        test::eq(@ok(world.try_load(domains::FIRST)), true);
        test::eq(@catch(assets::try_get(&app.assets, domains::SECOND)), assets::NOT_LOADED);
        // Nearer than the default distance of a chunk, and far from the other chunks.
        add_camera(world, -50);

        app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 8), 0UL);
    };
}

fn void a_camera_at_the_exact_distance_loads_and_keeps_a_domain() @test
{
    @with_chunks(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = add_camera(world, -8);
        app.gems.update_gems();
        test::ne((ulong)domains::marked(world, 7), 0UL);

        world.get(camera, components::Transform).position.x = -10;
        app.gems.update_gems();

        test::ne((ulong)domains::marked(world, 7), 0UL);
    };
}

// --- Private API ---

<* Runs the body with the gem and three chunks in a row along X, each with a side of 10 and a distance of 8. *>
macro @with_chunks(; @body(app::Application* app, ecs::World* world, Machine* machine))
{
    domains::@with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        machine.libraries[0] = STREAMING;
        test::eq(@ok(app.gems.try_load(app, "Gems/" +++ STREAMING_FILE)), true);
        add_chunk(world, domains::FIRST, 0);
        add_chunk(world, domains::SECOND, 10);
        add_chunk(world, domains::THIRD, 20);
        @body(app, world, machine);
    };
}

<* @param [&inout] world *>
fn ecs::Entity add_chunk(ecs::World* world, assets::Handle{assets::Domain} domain, float x)
{
    ecs::Entity chunk = world.create();
    world.set(chunk, (components::Transform){ .position = { x, 0, 0 } });
    world.set(chunk, (world_streaming::Chunk){ .domain = domain, .size = 10, .distance = 8 });
    return chunk;
}

<*
 Puts the camera of a player at `x`, 5 metres into the chunks in the other two directions.

 @param [&inout] world
*>
fn ecs::Entity add_camera(ecs::World* world, float x)
{
    ecs::Entity camera = world.create();
    world.set(camera, components::DEFAULT_CAMERA);
    world.set(camera, (components::Transform){ .position = { x, 5, 5 } });
    world.add_tag(camera, "player");
    return camera;
}
