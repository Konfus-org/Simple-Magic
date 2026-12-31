<* The camera that the player looks through. A renderer and a gem that streams the world must agree on it. *>
module magic::ecs;
import std::math, magic, magic::ecs::components;

// --- Types ---

<* A copy of the components of the camera. *>
struct Eye
{
    components::Transform transform;
    components::Camera camera;
}

struct CameraRow @private
{
    components::Transform* transform; // Not owned.
    components::Camera* camera; // Not owned.
}

// --- Public API ---

<*
 Gives the first camera that can see. A camera cannot see if its angle or its distances are wrong, or if its place is
 not a number.

 @param [&inout] self
 @return? NOT_FOUND
*>
fn ecs::Eye? World.try_find_eye(&self)
{
    self.@each(CameraRow; ecs::Entity entity, CameraRow it)
    {
        if (can_see(it)) return { *it.transform, *it.camera };
    };
    return NOT_FOUND~;
}

// --- Private API ---

module magic::ecs @private;
import std::math, magic, magic::ecs::components;

fn bool can_see(ecs::CameraRow it)
{
    components::Camera* camera = it.camera;
    maths::Vector3 place = it.transform.position;
    return camera.field_of_view > 0 && camera.field_of_view < 180
        && camera.near > 0 && camera.far > camera.near
        && math::is_finite(place.x + place.y + place.z);
}
