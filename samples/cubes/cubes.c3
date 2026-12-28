<*
 A sample: a small realm of cubes to walk through. The town is there from the start, and a key brings the garden and
 takes it away.

 Build it with `./build.sh`, and run `./cubes` in the folder of the build output.
*>
module cubes;
import std::math, magic;

// --- Constants and faults ---

// The ids are the ones in the `.meta` files of the assets.
const assets::Handle{assets::Realm} REALM = { 100 };

const assets::Handle{assets::Domain} TOWN = { 101 };

const assets::Handle{assets::Domain} GARDEN = { 102 };

const assets::Handle{assets::Model} CUBE = { 110 };

const assets::Handle{assets::Material} GOLD = { 121 };

const float WALK_SPEED = 6; // In metres for each second.

const float TURN_SPEED = 90; // In degrees for each second.

const float MAX_PITCH = 85; // In degrees. A person cannot look farther up or down without a turn.

// --- Types ---

<* A component of this game: the entity turns around its +Y. *>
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
    float[<3>] position; // Of the player.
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
    app.log.info("Walk with W, A, S and D. Look with the arrow keys. G brings and removes the garden. Escape exits.");
    if (catch err = open_realm(app))
    {
        app.log.error("The realm did not open: %s.", err);
        return;
    }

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
        it.transform.rotation = components::rotation(0, it.spin.angle);
    };

    if (app.input.is_key_released(G)) toggle_garden(app);
    if (app.input.is_key_released(ESCAPE)) app.events.queue(self, { .code = APP_REQUEST_EXIT });
}

<*
 Opens the realm with its town, and puts a cube that turns there.

 @param [&inout] app
*>
fn void? open_realm(app::Application* app)
{
    app.scene.try_open(REALM)!;
    app.scene.try_load(TOWN)!;

    // A game can also make an entity in code. It must then load the assets of the
    // entity. The app frees them when it closes.
    assets::try_load(&app.assets, CUBE)!;
    assets::try_load(&app.assets, GOLD)!;
    ecs::Entity cube = app.world.create();
    components::Transform transform = components::DEFAULT_TRANSFORM;
    transform.position = { 25, 2.5, 20 };
    transform.scale = { 1.5, 1.5, 1.5 };
    app.world.set(cube, transform);
    app.world.set(cube, (components::Renderer){ .model = CUBE, .materials[0] = GOLD });
    app.world.set(cube, (Spin){ .speed = 45 });
}

<* @param [&inout] app *>
fn void toggle_garden(app::Application* app)
{
    if (app.scene.is_loaded(GARDEN))
    {
        app.scene.unload(GARDEN);
        return;
    }
    if (catch err = app.scene.try_load(GARDEN)) app.log.error("The garden did not load: %s.", err);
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
    float[<3>] step = { push(input, D, A), 0, push(input, W, S) };
    self.position += components::rotation(0, self.yaw).rotate_vec3(step) * WALK_SPEED * seconds;
}

<*
 @param [&in] self
 @param [&inout] app
*>
fn void Cubes.place_player(&self, app::Application* app)
{
    components::Transform transform = components::DEFAULT_TRANSFORM;
    transform.position = self.position;
    transform.rotation = components::rotation(self.pitch, self.yaw);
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
