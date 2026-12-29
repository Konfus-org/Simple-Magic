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
