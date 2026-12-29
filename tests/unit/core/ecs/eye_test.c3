<* Tests of the camera that the player looks through. *>
module magic::tests::ecs::domains;
import magic, magic::ecs::components;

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
