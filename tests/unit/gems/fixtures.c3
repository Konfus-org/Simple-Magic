<* The `Api` table and the gems that the gems tests share. *>
module magic::tests::gems;
import magic;

// --- Constants and faults ---

const String GREET = "magic::tests::gems::TestApi.greet";

const String COUNT = "magic::tests::gems::TestApi.count";

const String HOT_FILE = "hot" +++ platform::LIBRARY_EXT;

const String WARM_FILE = "warm" +++ platform::LIBRARY_EXT;

const String UNLOADER_FILE = "unloader" +++ platform::LIBRARY_EXT;

const FakeLibrary HOT = { .file = HOT_FILE, .describe = &describe_hot };

const FakeLibrary WARM = { .file = WARM_FILE, .describe = &describe_warm };

// The name comes before "hot" in the folder, so the gem that it requires comes later.
const FakeLibrary DEPENDENT = {
    .file = "dependent" +++ platform::LIBRARY_EXT,
    .describe = &describe_dependent,
};

const FakeLibrary ANOTHER_ABI = {
    .file = "another_abi" +++ platform::LIBRARY_EXT,
    .describe = &describe_another_abi,
};

const FakeLibrary COMMANDER = {
    .file = "commander" +++ platform::LIBRARY_EXT,
    .describe = &describe_commander,
};

const FakeLibrary HEARER = { .file = "hearer" +++ platform::LIBRARY_EXT, .describe = &describe_hearer };

const FakeLibrary POLLER = { .file = "poller" +++ platform::LIBRARY_EXT, .describe = &describe_poller };

const FakeLibrary UNLOADER = { .file = UNLOADER_FILE, .describe = &describe_unloader };

const FakeLibrary NOT_A_GEM = { .file = "not_a_gem" +++ platform::LIBRARY_EXT };

const FakeLibrary NOT_A_LIBRARY = { .file = "notes.txt", .describe = &describe_warm };

// --- Types ---

<* The state of the hearer. *>
struct Hearer (debug::LogSink)
{
    Machine* machine; // Keeps each line in its calls. Not owned.
}

<* A table that has the name and an entry of `graphics::Api`, in a different module. *>
struct Api
{
    GreetFn init;
}

struct TestApi
{
    GreetFn greet;
    CountFn count;
}

<* The state of the gem "hot". *>
struct HotState
{
    debug::Log* log;
    usz loads;
}

<* The state of a later build of the gem "hot". *>
struct GrownHotState
{
    HotState old;
    usz more;
}

alias GreetFn = fn int();

alias CountFn = fn int(int);

// --- Public API ---

fn int default_greet() => 1;

fn int default_count(int x) => x;

fn int gem_greet() => 2;

fn TestApi defaults() => { &default_greet, &default_count };

macro @with_apis(; @body(gems::Apis* registry, debug::Log* log, Heard* heard))
{
    support::@with_heard_log(; debug::Log* log, Heard* heard)
    {
        app::Application app;
        app.apis.init(&app);
        defer app.apis.free();
        @body(&app.apis, log, heard);
    };
}

<*
 @param [&in] listener : "the app"
 @param [in] sender
 @param [&in] evt
*>
fn bool hear_resize(void* listener, void* sender, events::Event* evt)
{
    ((app::Application*)listener).log.info("hot: heard %s", evt.code);
    return false;
}

<* @param [&inout] gem *>
fn void hot_on_load(gems::Gem* gem)
{
    HotState* state = gem.state;
    state.log = &gem.owner.log;
    state.loads++;
    state.log.info("hot: loaded, load %d", state.loads);
    gem.listen(gem.owner, &hear_resize, WINDOW_RESIZED);
}

<* @param [&inout] gem *>
fn void hot_on_unload(gems::Gem* gem)
{
    gem.owner.log.info("hot: unloaded after load %d", ((HotState*)gem.state).loads);
}

<* @param [&inout] window *>
fn bool hot_apply(platform::Window* window) => ((Machine*)window.backend).did("hot: applied");

<* @param [&out] desc *>
fn uint describe_hot(void* desc, uint abi) => describe_hot_with(desc, abi, gems::@state(HotState));

<* @param [&out] desc *>
fn uint describe_grown_hot(void* desc, uint abi) => describe_hot_with(desc, abi, gems::@state(GrownHotState));

<* @param [&out] desc *>
fn uint describe_waiting(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "waiting",
        "1.0",
        "Requires itself",
        "The tests",
        requires: { "waiting" },
        state: gems::@state(HotState)
    );
}

<* @param [&out] desc *>
fn uint describe_hot_with(void* desc, uint abi, gems::State state)
{
    return gems::describe(
        desc,
        abi,
        "hot",
        "1.0",
        "Reloads hot",
        "The tests",
        hooks: { .on_load = &hot_on_load, .on_unload = &hot_on_unload },
        implements: gems::@implements((platform::WindowApi){ .apply = &hot_apply }),
        state: state
    );
}

<* @param [&inout] gem *>
fn void warm_on_load(gems::Gem* gem) => gem.owner.log.info("warm: loaded");

<* @param [&inout] gem *>
fn void warm_on_unload(gems::Gem* gem) => gem.owner.log.info("warm: unloaded");

<* @param [&out] desc *>
fn uint describe_warm(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "warm",
        "1.0",
        "Reloads warm",
        "The tests",
        hooks: { .on_load = &warm_on_load, .on_unload = &warm_on_unload },
        reload: WARM
    );
}

<* @param [&inout] gem *>
fn void unloader_on_unload(gems::Gem* gem)
{
    gems::Gem* warm = gem.owner.gems.find("warm");
    if (warm) gem.owner.gems.unload(warm);
}

<* @param [&out] desc *>
fn uint describe_unloader(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "unloader",
        "1.0",
        "Unloads the gem warm when it unloads",
        "The tests",
        hooks: { .on_unload = &unloader_on_unload }
    );
}

<* @param [&inout] gem *>
fn void dependent_on_load(gems::Gem* gem)
{
    gem.owner.log.info("dependent: loaded, hot is %s", gem.owner.gems.find("hot") ? "up" : "missing");
}

<* @param [&out] desc *>
fn uint describe_dependent(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "dependent",
        "1.0",
        "Requires hot",
        "The tests",
        requires: { "hot" },
        hooks: { .on_load = &dependent_on_load }
    );
}

<*
 @param [in] context
 @param [&inout] app
 @param [in] args
*>
fn void shout(void* context, app::Application* app, String[] args)
{
    app.log.info("commander: shout %s", args.len ? args[0] : "nothing");
}

<*
 @param [in] context
 @param [&inout] app
 @param [in] args
*>
fn void whisper(void* context, app::Application* app, String[] args) => app.log.info("whisper");

<* @param [&inout] gem *>
fn void commander_on_load(gems::Gem* gem) => (void)gem.register_command({ .name = "shout", .action = &shout });

<* @param [&out] desc *>
fn uint describe_commander(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "commander",
        "1.0",
        "Registers a command",
        "The tests",
        hooks: { .on_load = &commander_on_load }
    );
}

<*
 @param [&in] self
 @param [&in] line
*>
fn void Hearer.write(&self, debug::Line* line) @dynamic => (void)self.machine.did("hearer: logged %s", line.message);

<*
 @param [&inout] listener : "the machine, which keeps the event in its calls"
 @param [in] sender
 @param [&in] evt
*>
fn bool hearer_event(void* listener, void* sender, events::Event* evt)
{
    ((Machine*)listener).did("hearer: heard %s", evt.code);
    return false;
}

<* @param [&inout] gem *>
fn void hearer_on_load(gems::Gem* gem)
{
    Hearer* self = gem.state;
    self.machine = gem.owner.window.backend;
    gem.add_log_sink(self);
    gem.listen(gem.owner.window.backend, &hearer_event);
}

<* @param [&out] desc *>
fn uint describe_hearer(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "hearer",
        "1.0",
        "Hears each log line and each event",
        "The tests",
        hooks: { .on_load = &hearer_on_load },
        state: gems::@state(Hearer)
    );
}

<* @param [&inout] gem *>
fn void poller_on_poll_events(gems::Gem* gem)
{
    ((Machine*)gem.owner.window.backend).did("poller: polled");
    gem.owner.events.queue(null, { .code = WINDOW_OPENED });
}

<* @param [&out] desc *>
fn uint describe_poller(void* desc, uint abi)
{
    return gems::describe(
        desc,
        abi,
        "poller",
        "1.0",
        "Queues one event each frame",
        "The tests",
        hooks: { .on_poll_events = &poller_on_poll_events }
    );
}

<*
 The entry point of a gem with a different ABI version, which fills in nothing.

 @param [&out] desc
*>
fn uint describe_another_abi(void* desc, uint abi) => gems::ABI_VERSION + 1;

<* Runs the body with an open app, on a machine that has `libraries` in its gem folder. *>
macro @with_gems(FakeLibrary[] libraries; @body(app::Application* app, Machine* machine))
{
    support::@with_app(support::NO_OPTIONS, libraries; app::Application* app, Machine* machine)
    {
        // The watcher is on in each build, because the tests that change a file update it directly.
        app.gems.watcher.enabled = true;
        @body(app, machine);
    };
}

<*
 The loaded gem called `name`; fails the test if it is not loaded.

 @param [&in] app
*>
fn gems::Gem* loaded(app::Application* app, String name)
{
    gems::Gem* gem = app.gems.find(name);
    if (!gem) test::@check(false, "'%s' is not loaded", name);
    return gem;
}

<*
 Update the watcher at each of `times`, in milliseconds since the app opened.

 @param [&inout] app
 @param [in] times
*>
fn void watch_at(app::Application* app, chrono::Millis[] times)
{
    foreach (now : times) app.gems.update(app, now);
}

// --- Private API ---

<* @param [&inout] self *>
fn void HotState.free(&self) => self.log.info("hot: freed after load %d", self.loads);
