<* The level of a model: how much detail an entity needs for the place that it takes in the picture. *>
module magic::graphics @private;
import std::math, magic, magic::ecs::components;

// --- Constants and faults ---

<* How much an entity must grow past the size of its level to get more detail, so that it does not go to and fro. *>
const float LEVEL_MARGIN = 1.1;

// --- Types ---

<* The level that an entity had, by its id. *>
struct LastLevel
{
    uint level;
    ulong frame;
}

// --- Private API ---

<*
 Gives the largest size that a camera sees of a model, as a part of the height of the window. The direction of the
 camera does not count: what is behind it can have a shadow in front, and a turn must not change the detail.

 @param [&in] self
 @param [in] eyes
 @param [&in] place
 @param layer : "of the entity"
*>
fn float ModelCopy.size_for(&self, ecs::Eye[] eyes, components::Transform* place, uint layer)
{
    maths::Vector3 scale = place.scale;
    float radius = self.radius * max(math::abs(scale.x), math::abs(scale.y), math::abs(scale.z));
    maths::Vector3 middle = place.position + place.rotation * (self.middle * scale);
    float size;
    foreach (&eye : eyes)
    {
        if (!(eye.camera.layers >> layer & 1)) continue;
        float distance = (middle - eye.transform.position).length();
        float angle = eye.camera.field_of_view * (float)math::PI / 360;
        size = max(size, radius * eye.camera.area.height / (distance * math::tan(angle)));
    }
    return size;
}

<*
 Gives the level for a size. 0 is the full model.

 @param [&in] self
 @param last : "the level that the entity has now"
*>
fn uint ModelCopy.level_for(&self, float size, uint last)
{
    uint level;
    for (uint next = 1; next < self.levels.len; next++)
    {
        float limit = self.levels[next].size;
        if (next <= last) limit *= LEVEL_MARGIN;
        if (size >= limit) break;
        level = next;
    }
    return level;
}
