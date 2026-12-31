<* The cameras that can see. A renderer and a gem that streams the world must agree on the one of the player. *>
module magic::ecs;
import std::collections::list, std::math, std::sort, magic, magic::ecs::components;

// --- Types ---

<* A copy of the components of a camera. Its `area` and `layers` are set, also when the camera leaves them out. *>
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
 Gives the camera that the player looks through: the one with the lowest `order` of those that draw into the window, or
 the first of them if two have it. `find_eyes` says which cameras can see.

 @param [&inout] self
 @return? NOT_FOUND
*>
fn ecs::Eye? World.try_find_eye(&self)
{
    ecs::Eye found;
    bool has_found;
    self.@each(CameraRow; ecs::Entity entity, CameraRow it)
    {
        ecs::Eye eye = eye_of(it);
        bool is_lower = !has_found || eye.camera.order < found.camera.order;
        if (is_lower && !eye.camera.target.id && eye.can_see())
        {
            found = eye;
            has_found = true;
        }
    };
    return has_found ? found : NOT_FOUND~;
}

<*
 Gives each camera that can see, in the order of their draws: first those that draw into a texture, which a camera after
 them can show, and then by their `order`. A camera cannot see if its angle, its distances or its area are wrong, or if
 its place is not a number.

 @param [&inout] self
 @param [&inout] eyes : "gets only these cameras"
*>
fn void World.find_eyes(&self, List{ecs::Eye}* eyes)
{
    eyes.clear();
    self.@each(CameraRow; ecs::Entity entity, CameraRow it)
    {
        ecs::Eye eye = eye_of(it);
        if (eye.can_see()) eyes.push(eye);
    };
    sort::insertionsort(eyes.array_view(), &compare_eyes); // It keeps the order of two that are equal.
}

// --- Private API ---

module magic::ecs @private;
import std::math, magic, magic::ecs::components;

fn ecs::Eye eye_of(ecs::CameraRow it)
{
    ecs::Eye eye = { *it.transform, *it.camera };
    maths::Area* area = &eye.camera.area;
    if (!area.x && !area.y && !area.width && !area.height) *area = { .width = 1, .height = 1 };
    if (!eye.camera.layers) eye.camera.layers = components::ALL_LAYERS;
    return eye;
}

<* @param [&in] self *>
fn bool Eye.can_see(&self)
{
    components::Camera* camera = &self.camera;
    maths::Vector3 place = self.transform.position;
    return camera.field_of_view > 0 && camera.field_of_view < 180
        && camera.near > 0 && camera.far > camera.near
        && camera.area.is_valid()
        && math::is_finite(place.x + place.y + place.z);
}

<*
 @param [&in] a
 @param [&in] b
*>
fn int compare_eyes(ecs::Eye* a, ecs::Eye* b)
{
    bool is_texture = a.camera.target.id != 0;
    if (is_texture != (b.camera.target.id != 0)) return is_texture ? -1 : 1;
    if (a.camera.order == b.camera.order) return 0;
    return a.camera.order < b.camera.order ? -1 : 1;
}
