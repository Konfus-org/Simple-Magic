<* Tests of the camera that the player looks through. *>
module magic::tests::ecs::domains;
import std::collections::list, magic, magic::ecs::components;

// --- Public API ---

fn void the_eye_is_the_first_camera_that_can_see() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        test::@error(world.try_find_eye(), NOT_FOUND);
        ecs::Entity off = world.create();
        world.set(off, components::DEFAULT_TRANSFORM);
        world.set(off, (components::Camera){ .near = 1, .far = 10 });
        ecs::Entity lost = world.create();
        world.set(lost, (components::Transform){ .position = { float::nan, 0, 0 } });
        world.set(lost, components::DEFAULT_CAMERA);
        ecs::Entity seeing = world.create();
        world.set(seeing, (components::Transform){ .position = { 4, 0, 0 } });
        world.set(seeing, components::DEFAULT_CAMERA);

        ecs::Eye? eye = world.try_find_eye();

        test::eq(@ok(eye), true);
        test::eq((eye ?? (ecs::Eye){}).transform.position.x, 4.0f);
    };
}

fn void a_camera_with_a_wrong_lens_is_not_the_eye() @test
{
    const components::Camera[*] WRONG = {
        { .field_of_view = 0, .near = 1, .far = 10 },
        { .field_of_view = 180, .near = 1, .far = 10 },
        { .field_of_view = 60, .near = 0, .far = 10 },
        { .field_of_view = 60, .near = 10, .far = 10 },
        { .field_of_view = 60, .near = 1, .far = 10, .area = { 0, 0, 1, 0 } },
        { .field_of_view = 60, .near = 1, .far = 10, .area = { 0.5, 0, 0.6, 1 } },
    };
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        ecs::Entity camera = world.create();
        world.set(camera, components::DEFAULT_TRANSFORM);
        foreach (lens : WRONG)
        {
            world.set(camera, lens);
            test::@error(world.try_find_eye(), NOT_FOUND);
        }
        world.set(camera, (components::Camera){ .field_of_view = 60, .near = 1, .far = 10 });

        test::eq(@ok(world.try_find_eye()), true);
    };
}

fn void the_eye_is_the_lowest_camera_of_the_window() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 1, { .order = 1 });
        add_camera(world, 2);
        add_camera(world, 3);
        add_camera(world, 4, { .order = -1, .target = { 9 } });

        ecs::Eye? eye = world.try_find_eye();

        test::eq((eye ?? (ecs::Eye){}).transform.position.x, 2.0f);
    };
}

fn void a_camera_with_a_target_is_not_the_eye() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 1, { .target = { 9 } });
        components::Camera wrong = { .target = { 999 } };
        test::eq(assets::load(&app.assets, &wrong), 1U);
        add_camera(world, 2, wrong);

        test::@error(world.try_find_eye(), NOT_FOUND);
    };
}

fn void the_eyes_are_in_the_order_of_their_draws() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        add_camera(world, 1, { .order = 3 });
        add_camera(world, 2, { .order = -1 });
        add_camera(world, 3, { .order = 9, .target = { 9 } });
        add_camera(world, 4, { .order = 3 });
        add_camera(world, 5, { .order = 8, .target = { 9 } });
        add_camera(world, 6, { .area = { 0, 0, 2, 2 } }); // It cannot see.
        List{ecs::Eye} eyes;
        eyes.init(mem);
        defer eyes.free();
        eyes.push({}); // From the frame before.

        world.find_eyes(&eyes);

        const float[*] PLACES = { 5, 3, 2, 1, 4 };
        test::eq(eyes.len(), PLACES.len);
        foreach (i, place : PLACES) test::eq(eyes[i].transform.position.x, place);
    };
}

// --- Private API ---

module magic::tests::ecs::domains @private;
import magic, magic::ecs::components;

<*
 @param [&inout] world
 @param x : "its place"
 @param camera : "with the lens of `DEFAULT_CAMERA`"
*>
fn void add_camera(ecs::World* world, float x, components::Camera camera = {})
{
    camera.field_of_view = 60;
    camera.near = 1;
    camera.far = 100;
    components::Transform place = components::DEFAULT_TRANSFORM;
    place.position.x = x;
    ecs::Entity entity = world.create();
    world.set(entity, place);
    world.set(entity, camera);
}
