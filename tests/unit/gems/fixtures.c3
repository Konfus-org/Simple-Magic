<*
 What the gems tests share: `TestApi`, a table of function pointers to
 register and implement, and three gems written here in the test program. A
 `Machine` serves them as the libraries in its gem folder, so loading and
 reloading them opens nothing.
*>
module magic::tests::gems;
import magic;

alias GreetFn = fn int();

alias CountFn = fn int(int);

const String GREET = "magic::tests::gems::TestApi.greet";

const String COUNT = "magic::tests::gems::TestApi.count";

const String HOT_FILE = "hot" +++ platform::LIBRARY_EXT;

const String WARM_FILE = "warm" +++ platform::LIBRARY_EXT;

const FakeLibrary HOT = { .file = HOT_FILE, .describe = &describe_hot, .code = &forgotten_listener };

const FakeLibrary WARM = { .file = WARM_FILE, .describe = &describe_warm };

// Named to be listed ahead of hot: what it requires comes later in the folder.
const FakeLibrary DEPENDENT = { .file = "dependent" +++ platform::LIBRARY_EXT, .describe = &describe_dependent };

const FakeLibrary ANOTHER_ABI = { .file = "another_abi" +++ platform::LIBRARY_EXT, .describe = &describe_another_abi };

const FakeLibrary NOT_A_GEM = { .file = "not_a_gem" +++ platform::LIBRARY_EXT };

const FakeLibrary NOT_A_LIBRARY = { .file = "notes.txt", .describe = &describe_warm };

struct TestApi
{
    GreetFn greet;
    CountFn count;
}

fn int default_greet() => 1;

fn int default_count(int x) => x;

fn int gem_greet() => 2;

fn TestApi defaults() => { &default_greet, &default_count };

macro @with_apis(; @body(Apis* registry, Heard* heard))
{
    support::@with_heard_log(; Log* log, Heard* heard)
    {
        Apis registry;
        registry.init(mem, log);
        defer registry.free();
        @body(&registry, heard);
    };
}

// hot: reports its hooks in the log, counts its loads in its state slot,
// implements the platform's sleep, and leaves an event listener registered on
// purpose, so the loader's sweep has something to drop.

<* @param [&in] listener : "the app" *>
fn bool forgotten_listener(void* listener, void* sender, Event* evt)
{
    ((App*)listener).log.info("hot: heard %s", evt.code);
    return false;
}

<*
 @param [&inout] owner
 @param [&inout] state : "how many times the gem has been loaded"
*>
fn void hot_on_load(App* owner, void** state)
{
    *state = (void*)((uptr)*state + 1);
    owner.log.info("hot: loaded, load %d", (uptr)*state);
    owner.events.listen(WINDOW_RESIZED, owner, &forgotten_listener); // Never unlistened.
}

<*
 @param [&inout] owner
 @param [&in] state
*>
fn void hot_on_unload(App* owner, void** state) => owner.log.info("hot: unloaded after load %d", (uptr)*state);

<* @param [&inout] platform *>
fn void hot_sleep(Platform* platform, Millis ms) => platform.log.info("hot: slept");

fn uint describe_hot(void* desc, uint abi)
{
    return gems::describe(desc, abi, "hot", "1.0", "Reloads hot", "The tests",
        hooks: { .on_load = &hot_on_load, .on_unload = &hot_on_unload },
        implements: gems::@implements((platform::Api){ .sleep = &hot_sleep }));
}

// warm: cannot be swapped while the app runs.

<* @param [&inout] owner *>
fn void warm_on_load(App* owner, void** state) => owner.log.info("warm: loaded");

<* @param [&inout] owner *>
fn void warm_on_unload(App* owner, void** state) => owner.log.info("warm: unloaded");

fn uint describe_warm(void* desc, uint abi)
{
    return gems::describe(desc, abi, "warm", "1.0", "Reloads warm", "The tests",
        hooks: { .on_load = &warm_on_load, .on_unload = &warm_on_unload },
        reload: WARM);
}

// dependent: requires hot.

<* @param [&inout] owner *>
fn void dependent_on_load(App* owner, void** state)
{
    owner.log.info("dependent: loaded, hot is %s", owner.gems.find("hot") ? "up" : "missing");
}

fn uint describe_dependent(void* desc, uint abi)
{
    return gems::describe(desc, abi, "dependent", "1.0", "Requires hot", "The tests",
        requires: { "hot" },
        hooks: { .on_load = &dependent_on_load });
}

<* A gem built against another engine: it fills nothing in. *>
fn uint describe_another_abi(void* desc, uint abi) => gems::ABI_VERSION + 1;

<*
 Run the body with an app open on a machine whose gem folder holds
 `libraries`. The app's file watcher is on, whatever the build: the tests
 that change files update it by hand.
*>
macro @with_gems(FakeLibrary[] libraries; @body(App* app, Machine* machine))
{
    support::@with_app(support::NO_OPTIONS, libraries; App* app, Machine* machine)
    {
        app.gems.watcher.enabled = true;
        @body(app, machine);
    };
}

<*
 The loaded gem called `name`; fails the test if it is not loaded.

 @param [&in] app
*>
fn Gem* loaded(App* app, String name)
{
    Gem* gem = app.gems.find(name);
    if (!gem) test::@check(false, "'%s' is not loaded", name);
    return gem;
}

<*
 Update the watcher at each of `times`, in milliseconds since the app opened.

 @param [&inout] app
 @param [in] times
*>
fn void watch_at(App* app, Millis[] times)
{
    foreach (now : times) app.gems.update(now);
}
