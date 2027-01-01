<* The components that each app has: where an entity is, what it looks like and from where a player sees it. *>
module magic::ecs::components;
import magic;

// --- Constants and faults ---

<* The largest number of materials of one entity. *>
const usz MAX_MATERIALS = 8;

<* The number of layers that an entity can be in. *>
const uint MAX_LAYERS = 8;

<* The `layers` of a camera that sees each layer. *>
const char ALL_LAYERS = 0xFF;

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
    char layer; // From 0 to 7. Only a camera that sees the layer shows the entity.
    char level; // How simple the model is: 0 for the full one, 1 for its first level. The gem `lod` sets it.
}

<*
 From where a person sees the world, on an entity that also has a `Transform`. It looks along its +Z. With only the
 first three fields, it fills the window. More cameras make a split screen, a map in a corner or the picture on a
 screen.
*>
struct Camera
{
    float field_of_view; // From the bottom to the top of the picture, in degrees.
    float near; // The distance where the picture starts, in metres. More than 0.
    float far; // The distance where the picture ends, in metres.
    // The texture that the camera draws into, which a material can show. None for the window. It must be a texture with
    // no pixels, and must have a user. A model that shows it is not in the picture of this camera.
    assets::Handle{assets::Texture} target;
    maths::Area area; // The part of the window or the texture that it fills. All zero for the whole of it.
    int order; // A camera with a higher one draws over the others.
    char layers; // The layers that it sees: 1 for layer 0, 2 for layer 1, 4 for layer 2, and their sum. 0 for each one.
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
