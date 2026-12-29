<* The components that each app has: where an entity is, what it looks like and from where a player sees it. *>
module magic::ecs::components;
import magic;

// --- Constants and faults ---

<* The largest number of materials of one entity. *>
const usz MAX_MATERIALS = 8;

<* The transform of an entity at the origin, with the size and the direction of its model. *>
const components::Transform DEFAULT_TRANSFORM = { .rotation = maths::NO_ROTATION, .scale = { 1, 1, 1 } };

const components::Camera DEFAULT_CAMERA = { .field_of_view = 60, .near = 0.1, .far = 1000 };

<* A sun of a bright day. *>
const components::Light DEFAULT_LIGHT = {
    .kind = SUN, .color = { 1, 1, 1 }, .intensity = 100000, .range = 10, .angle = 45
};

// --- Types ---

<*
 The place of an entity: +X right, +Y up, +Z forward, in metres. Start from `DEFAULT_TRANSFORM`, because an entity with
 a scale of 0 cannot be seen.
*>
struct Transform
{
    maths::Vector3 position;
    maths::Quaternion rotation; // Of length 1. `maths::rotation` makes one from angles.
    maths::Vector3 scale;
}

<*
 What a renderer draws for an entity that also has a `Transform`. The renderer draws only assets that have a user, so
 load the model and the materials first. A `Domain` does that for its entities.
*>
struct Renderer
{
    assets::Handle{assets::Model} model;
    // The materials of the slots of the model. A slot with no material looks as `assets::DEFAULT_MATERIAL`.
    assets::Handle{assets::Material}[MAX_MATERIALS] materials;
}

<* The eye of the player, on an entity that also has a `Transform`. It looks along its +Z. *>
struct Camera
{
    float field_of_view; // From the bottom to the top of the picture, in degrees.
    float near; // The distance where the picture starts, in metres. More than 0.
    float far; // The distance where the picture ends, in metres.
}

<* What a `Light` is. *>
enum LightKind
{
    SUN, // It has no place, and lights all the world. Only this kind makes shadows.
    POINT, // It lights each direction.
    SPOT, // It lights a cone.
}

<*
 A light, on an entity that also has a `Transform`. A sun and a spot shine along its +Z. A renderer can show only one
 sun. It shows a bright day if the world has no light.
*>
struct Light
{
    components::LightKind kind;
    maths::Vector3 color; // Red, green and blue, from 0 to 1, with linear light.
    float intensity; // The light on a surface that faces it, in lux: for a point and a spot, at 1 metre from it.
    float range; // Where the light of a point or a spot ends, in metres.
    float angle; // From one side of the cone of a spot to the other, in degrees.
}
