<* Tests of the cameras that can see. *>
module magic::tests::ecs::domains;
import std::collections::list, magic, magic::ecs::components;

// --- Public API ---

fn void only_a_camera_that_can_see_is_an_eye() @test
{
    @with_world(; app::Application* app, ecs::World* world, Machine* machine)
    {
        List{ecs::Eye} eyes;
        eyes.init(mem);
        defer eyes.free();
        ecs::Entity off = world.create();
        world.set(off, components::DEFAULT_TRANSFORM);
        world.set(off, (components::Camera){ .near = 1, .far = 10 });
        ecs::Entity lost = world.create();
        world.set(lost, (components::Transform){ .position = { float::nan, 0, 0 } });
        world.set(lost, components::DEFAULT_CAMERA);
        ecs::Entity seeing = world.create();
        world.set(seeing, (components::Transform){ .position = { 4, 0, 0 } });
        world.set(seeing, components::DEFAULT_CAMERA);

        world.find_eyes(&eyes);

        test::eq(eyes.len(), 1);
        test::eq((ulong)eyes[0].entity, (ulong)seeing);
        test::eq(eyes[0].transform.position.x, 4.0f);
    };
}

fn void a_camera_with_a_wrong_lens_is_no_eye() @test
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
        List{ecs::Eye} eyes;
        eyes.init(mem);
        defer eyes.free();
        ecs::Entity camera = world.create();
        world.set(camera, components::DEFAULT_TRANSFORM);
        foreach (lens : WRONG)
        {
            world.set(camera, lens);
            world.find_eyes(&eyes);
            test::eq(eyes.len(), 0);
        }
        world.set(camera, (components::Camera){ .field_of_view = 60, .near = 1, .far = 10 });

        world.find_eyes(&eyes);
        test::eq(eyes.len(), 1);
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
