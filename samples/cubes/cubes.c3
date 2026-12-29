<*
 A sample: a town and a garden of cubes to walk through. The garden is to the right of the town.

 Build it with `./build.sh`, and run `./cubes` in the folder of the build output.
*>
module cubes;
import std::math, magic;

// --- Constants and faults ---

// Each id is the one in the `.meta` file of the domain.

<* What is always there. *>
const assets::Handle{assets::Domain} START = { 100 };

const assets::Handle{assets::Domain} TOWN = { 101 };

const assets::Handle{assets::Domain} GARDEN = { 102 };

const float WALK_SPEED = 6; // In metres for each second.

const float TURN_SPEED = 90; // In degrees for each second.

const float MAX_PITCH = 85; // In degrees. A person cannot look farther up or down without a turn.

// --- Types ---

<* A component of this game: the entity turns around its +Y. The file of the town gives one to a cube. *>
struct Spin
{
    float speed; // In degrees for each second.
    float angle; // In degrees.
}

<* An entity that turns. *>
struct Spinning
{
    components::Transform* transform; // Not owned.
    Spin* spin; // Not owned.
}

<* The state of the game, which stays across a warm reload. *>
struct Cubes (app::Hooks)
{
    ecs::Entity player; // The entity with the camera.
    maths::Vector3 position; // Of the player.
    float pitch; // Where the player looks, in degrees.
    float yaw;
}

// --- Public API ---

fn int main(String[] args)
{
    Cubes cubes = { .position = { 25, 2, 4 }, .pitch = 5 };
    app::Application app;
    app::Config config = {
        .hooks = &cubes,
        .name = "Cubes",
        .dirs = { .root = ".", .gem_folder = "Gems", .asset_folder = "Assets/cubes" },
    };
    return app.run(args, config);
}

// --- Private API ---

<*
 Fills the world. A warm reload also calls it, because the world is then empty.

 @param [&inout] self
 @param [&inout] app
*>
fn void Cubes.on_init(&self, app::Application* app) @dynamic
{
    app.log.info("Walk with W, A, S and D. Look with the arrow keys. Escape exits.");
    // Before the town, which has an entity that turns.
    app.world.register(ecs::component_type{Spin}());
    // The log of the assets says why a domain does not load.
    (void)app.world.try_load(START);
    (void)app.world.try_load(TOWN);
    (void)app.world.try_load(GARDEN, { 50, 0, 0 });

    self.player = app.world.create();
    app.world.set(self.player, components::DEFAULT_CAMERA);
    self.place_player(app);
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void Cubes.on_update(&self, app::Application* app, chrono::Millis dt) @dynamic
{
    float seconds = (float)(dt / 1000);
    self.move_player(app, seconds);
    self.place_player(app);
    app.world.@each(Spinning; ecs::Entity entity, Spinning it)
    {
        it.spin.angle += it.spin.speed * seconds;
        it.transform.rotation = maths::rotation(0, it.spin.angle);
    };

    if (app.input.is_key_released(ESCAPE)) app.events.queue(self, { .code = APP_REQUEST_EXIT });
}

<*
 Moves and turns the player as the keys say.

 @param [&inout] self
 @param [&in] app
*>
fn void Cubes.move_player(&self, app::Application* app, float seconds)
{
    platform::Input* input = &app.input;
    self.yaw += push(input, RIGHT, LEFT) * TURN_SPEED * seconds;
    self.pitch += push(input, DOWN, UP) * TURN_SPEED * seconds;
    self.pitch = math::clamp(self.pitch, -MAX_PITCH, MAX_PITCH);

    // Only the yaw, so that a player who looks down does not walk into the ground.
    maths::Vector3 step = { push(input, D, A), 0, push(input, W, S) };
    self.position += maths::rotation(0, self.yaw).rotate_vec3(step) * WALK_SPEED * seconds;
}

<*
 @param [&in] self
 @param [&inout] app
*>
fn void Cubes.place_player(&self, app::Application* app)
{
    components::Transform transform = components::DEFAULT_TRANSFORM;
    transform.position = self.position;
    transform.rotation = maths::rotation(self.pitch, self.yaw);
    app.world.set(self.player, transform);
}

<*
 Gives 1, -1, or 0 if no key or each key is down.

 @param [&in] input
*>
fn float push(platform::Input* input, platform::KeyCode more, platform::KeyCode less)
{
    return (float)input.is_key_pressed(more) - (float)input.is_key_pressed(less);
}
