<* How an entity turns, and the matrix that moves, turns and scales a point. *>
module magic::maths;
import std::math;

// --- Constants and faults ---

<* The rotation that turns nothing. *>
const Quaternion NO_ROTATION = quaternion::IDENTITY{float};

// --- Types ---

<* A rotation, of length 1. `a * b` turns by `b` first. `maths::rotation` makes one from angles. *>
alias Quaternion = Quat;

<* A matrix of 4 rows and 4 columns. *>
alias Matrix4 = Matrix4f;

// --- Public API ---

<*
 Makes a rotation from angles in degrees: first the roll, then the pitch, then the yaw.

 @param pitch : "around +X; a positive one looks down"
 @param yaw : "around +Y; a positive one turns to the right"
 @param roll : "around +Z; a positive one leans to the left"
*>
fn Quaternion rotation(float pitch, float yaw, float roll = 0)
{
    Quaternion around_x = quaternion::from_axis_angle{float}({ 1, 0, 0 }, math::deg_to_rad(pitch));
    Quaternion around_y = quaternion::from_axis_angle{float}({ 0, 1, 0 }, math::deg_to_rad(yaw));
    Quaternion around_z = quaternion::from_axis_angle{float}({ 0, 0, 1 }, math::deg_to_rad(roll));
    return around_y * around_x * around_z;
}
