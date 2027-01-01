<*
 A sample: a cabin in the mountains, with 30 km of terrain and a forest of 56,000 trees. A day goes by in 24 minutes.

 Build it with `./build.sh`, and run `./cabin` in the folder of the build output.
*>
module cabin;
import std::math, std::math::quaternion, magic;

// --- Constants and faults ---

<* What is always there: the terrain, the cabin and a `Chunk` for each part of the forest. *>
const assets::Handle{assets::Domain}[*] ALWAYS_THERE = { { 300092 }, { 300093 } };

const float SPEED = 5; // Of the camera, in metres for each second.

const float FAST_FACTOR = 10; // How many times faster the camera goes with Shift.

const float DEGREES_PER_PIXEL = 0.15;

const float TURN_SPEED = 90; // With the arrow keys, in degrees for each second.

const float MAX_PITCH = 89; // In degrees.

const float START_HOUR = 15;

const float HOURS_PER_SECOND = 1.0 / 60;

const float LATITUDE = 35; // How far north of the equator the cabin is, in degrees.

const maths::Vector3 WEST = { -0.4226, 0, -0.9063 }; // Where the sun goes down.

const components::Light SUNLIGHT = { .kind = SUN, .color = { 1, 0.96, 0.9 }, .intensity = 120000 };

<* Much more than a real moon gives, because the renderer has one brightness for the day and the night. *>
const components::Light MOONLIGHT = { .kind = SUN, .color = { 0.75, 0.85, 1 }, .intensity = 12000 };

// --- Types ---

<* A component of this game: the light goes up and down as a flame does. The file of the cabin has some. *>
struct Flicker
{
    float depth; // How far the light goes from `intensity`, as a part of it.
    float intensity; // As in `components::Light`.
}

<* A light that flickers. *>
struct FlickerRow
{
    components::Light* light; // Not owned.
    Flicker* flicker; // Not owned.
}

<* The state of the game, which stays across a warm reload. *>
struct Cabin (app::Hooks)
{
    ecs::Entity player; // The entity with the camera.
    ecs::Entity sun; // Also the moon, because the renderer shows one sun.
    // As `double`, because the app can run thousands of frames in one second. A `float` loses steps that are so small.
    double[<3>] position; // Of the player.
    double hour; // From 0 to 24.
    double seconds; // Since the start.
    float pitch; // Where the player looks, in degrees.
    float yaw;
}

// --- Public API ---

fn int main(String[] args)
{
    Cabin cabin = { .position = { -3067.48, 1151.02, -220.29 }, .yaw = -65, .hour = START_HOUR };
    app::Application app;
    app::Config config = {
        .hooks = &cabin,
        .name = "Cabin",
        .dirs = {
            .root = ".",
            .gem_folder = "Gems",
            // The files that a person edits, so that a change shows at once. A release has a baked copy of them.
            .asset_folder = build::HOT_RELOAD ? "../../../samples/cabin/Assets" : "Assets/cabin",
            .cache_folder = "../../../deps/baked/cabin",
        },
    };
    return app.run(args, config);
}

// --- Private API ---

<*
 Fills the world. A warm reload also calls it, because the world is then empty.

 @param [&inout] self
 @param [&inout] app
*>
fn void Cabin.on_init(&self, app::Application* app) @dynamic
{
    app.log.info("Fly with W, A, S and D, and faster with Shift. Look with the right mouse button. Escape exits.");
    // Before the cabin, which has a fire.
    app.world.register_component(ecs::component_type{Flicker}());
    // If one does not load, a cube with its name is there, and the log of the assets says why.
    foreach (domain : ALWAYS_THERE) (void)app.world.try_load(domain);

    self.player = app.world.create();
    components::Camera camera = components::DEFAULT_CAMERA;
    camera.far = 40000;
    app.world.set(self.player, camera);
    app.world.add_tag(self.player, "player"); // The chunks load near it.
    self.sun = app.world.create();
    self.place_player(app);
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Cabin.on_update(&self, app::Application* app, chrono::Millis dt) @dynamic
{
    double seconds = dt / 1000;
    self.seconds += seconds;
    self.hour += seconds * HOURS_PER_SECOND;
    if (self.hour >= 24) self.hour -= 24;
    self.move_player(app, (float)seconds);
    self.place_player(app);

    // Three waves that do not line up, so that nobody sees the flicker repeat.
    double t = self.seconds;
    float wave = (float)(math::sin(t * 7.1) + math::sin(t * 13.3) + math::sin(t * 23.7)) / 3;
    app.world.@each(FlickerRow; ecs::Entity entity, FlickerRow it)
    {
        it.light.intensity = it.flicker.intensity * (1 + it.flicker.depth * wave);
    };

    if (app.input.is_key_released(ESCAPE)) app.events.queue(self, (events::AppExitRequest){});
}

<*
 Moves and turns the player as the keys and the mouse say.

 @param [&inout] self
 @param [&in] app
*>
fn void Cabin.move_player(&self, app::Application* app, float seconds)
{
    platform::Input* input = &app.input;
    self.yaw += key_axis(input, RIGHT, LEFT) * TURN_SPEED * seconds;
    self.pitch += key_axis(input, DOWN, UP) * TURN_SPEED * seconds;
    if (input.is_button_pressed(MOUSE_RIGHT))
    {
        maths::Vector2 moved = input.mouse_delta();
        self.yaw += moved.x * DEGREES_PER_PIXEL;
        self.pitch += moved.y * DEGREES_PER_PIXEL;
    }
    self.pitch = math::clamp(self.pitch, -MAX_PITCH, MAX_PITCH);

    maths::Vector3 step = { key_axis(input, D, A), 0, key_axis(input, W, S) };
    float speed = input.is_key_pressed(LEFT_SHIFT) ? SPEED * FAST_FACTOR : SPEED;
    self.position += (double[<3>])(maths::rotation(self.pitch, self.yaw).rotate_vec3(step) * speed * seconds);
}

<*
 Puts the player and the sun where they are now.

 @param [&in] self
 @param [&inout] app
*>
fn void Cabin.place_player(&self, app::Application* app)
{
    components::Transform eye = components::DEFAULT_TRANSFORM;
    eye.position = (maths::Vector3)self.position;
    eye.rotation = maths::rotation(self.pitch, self.yaw);
    app.world.set(self.player, eye);

    bool is_day = self.hour > 6 && self.hour < 18;
    components::Transform sky = components::DEFAULT_TRANSFORM;
    sky.rotation = sun_rotation((float)(is_day ? self.hour : self.hour + 12));
    app.world.set(self.sun, sky);
    app.world.set(self.sun, is_day ? SUNLIGHT : MOONLIGHT);
}

<* Gives the rotation of a sun that comes up at 6, is highest at 12 and goes down at 18. *>
fn maths::Quaternion sun_rotation(float hour)
{
    // To the north, level with the ground.
    maths::Vector3 axis = { WEST.z, 0, -WEST.x };
    // The light goes to the west as the sun comes up, and the +Z of the entity is where the light goes.
    maths::Quaternion west = maths::rotation(0, math::rad_to_deg(math::atan2(WEST.x, WEST.z)));
    maths::Quaternion turn = quaternion::from_axis_angle{float}(axis, math::deg_to_rad((hour - 6) * 15));
    maths::Quaternion tilt = quaternion::from_axis_angle{float}(WEST, math::deg_to_rad(LATITUDE));
    return tilt * turn * west;
}

<*
 Gives 1, -1, or 0 if no key or each key is down.

 @param [&in] input
*>
fn float key_axis(platform::Input* input, platform::KeyCode more, platform::KeyCode less)
{
    return (float)input.is_key_pressed(more) - (float)input.is_key_pressed(less);
}
