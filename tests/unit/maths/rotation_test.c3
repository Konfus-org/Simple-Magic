<* Tests of a rotation: how angles become one. *>
module magic::tests::maths;
import magic;

// --- Public API ---

fn void a_positive_yaw_turns_to_the_right() @test
{
    maths::Quaternion rotation = maths::rotation(0, 90);

    test::@check(is_near(rotation.rotate_vec3({ 0, 0, 1 }), { 1, 0, 0 }));
}

fn void a_positive_pitch_looks_down() @test
{
    maths::Quaternion rotation = maths::rotation(90, 0);

    test::@check(is_near(rotation.rotate_vec3({ 0, 0, 1 }), { 0, -1, 0 }));
}

fn void a_positive_roll_leans_to_the_left() @test
{
    maths::Quaternion rotation = maths::rotation(0, 0, 90);

    test::@check(is_near(rotation.rotate_vec3({ 0, 1, 0 }), { -1, 0, 0 }));
}

fn void the_pitch_comes_before_the_yaw() @test
{
    maths::Quaternion rotation = maths::rotation(90, 90);

    test::@check(is_near(rotation.rotate_vec3({ 0, 0, 1 }), { 0, -1, 0 }));
}

// --- Private API ---

fn bool is_near(maths::Vector3 a, maths::Vector3 b) => (a - b).length() < 0.0001;
