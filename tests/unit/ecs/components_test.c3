<* Tests of the components: how angles become a rotation. *>
module magic::tests::ecs;
import std::math, magic;

// --- Public API ---

fn void a_positive_yaw_turns_to_the_right() @test
{
    Quat rotation = components::rotation(0, 90);

    test::@check(is_near(rotation.rotate_vec3({ 0, 0, 1 }), { 1, 0, 0 }));
}

fn void a_positive_pitch_looks_down() @test
{
    Quat rotation = components::rotation(90, 0);

    test::@check(is_near(rotation.rotate_vec3({ 0, 0, 1 }), { 0, -1, 0 }));
}

fn void a_positive_roll_leans_to_the_left() @test
{
    Quat rotation = components::rotation(0, 0, 90);

    test::@check(is_near(rotation.rotate_vec3({ 0, 1, 0 }), { -1, 0, 0 }));
}

fn void the_pitch_comes_before_the_yaw() @test
{
    Quat rotation = components::rotation(90, 90);

    test::@check(is_near(rotation.rotate_vec3({ 0, 0, 1 }), { 0, -1, 0 }));
}

// --- Private API ---

fn bool is_near(float[<3>] a, float[<3>] b) => (a - b).length() < 0.0001;
