<*
 What the gems tests share.

 The probe gems in tests/gems, which build.sh builds into build/TestGems
 before the tests run. Each test loads copies of them from a folder of its
 own, so a test can change a gem's file without touching the build.

 And `TestApi`, a table of function pointers to register and implement.
*>
module magic::tests::gems;
import std::io, libc, magic;

const String PROBES = "build/TestGems";
const String HOT_PROBE = "probe-hot" +++ gems::SHARED_LIB_EXT;
const String WARM_PROBE = "probe-warm" +++ gems::SHARED_LIB_EXT;
const String DEPENDENT_PROBE = "probe-dependent" +++ gems::SHARED_LIB_EXT;

<* The running test's `Heard`, while it listens. *>
Heard* listening;

fn void hear(log::Level level, String file, int line, String message)
{
	if (listening) listening.add(message);
}

<* Starts `heard` listening to the log in on_init, so every gem's on_load is heard. *>
struct Listening (app::Hooks)
{
	Heard* heard;
	String gem_folder; // Where the app loads its gems from.
}

<* @param [&inout] app *>
fn void Listening.on_init(&self, App* app) @dynamic
{
	listening = self.heard;
	app.log.register(&hear);
	app.dirs.gem_folder = self.gem_folder;
}

<*
 Run the body with an app open on copies of `probes`, in a folder of the
 test's own, and `heard` listening to its log. The app's file watcher is on,
 whatever the build: the tests that change files update it by hand.
*>
macro @with_probes(String[] probes, String[] args = { "app" }, String from_folder = PROBES; @body(App* app, Heard* heard, String folder))
{
	Heard heard;
	heard.init();
	defer heard.free(); // Declared first, so it runs after the close.
	defer listening = null;

	support::@with_temp_folder("magic_gems_test"; String folder)
	{
		Platform files = { .api = platform::DEFAULTS };
		foreach (probe : probes)
		{
			String from = string::tformat("%s/%s", from_folder, probe);
			if (!files.copy_file(from, string::tformat("%s/%s", folder, probe)))
			{
				test::@check(false, "'%s' did not copy: build.sh builds it before the tests", from);
				return;
			}
		}

		Listening hooks = { &heard, folder };
		support::@with_app(args, &hooks; App* app)
		{
			app.gems.watcher.enabled = true;
			@body(app, &heard, folder);
		};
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
 Give the file a different modification time, as a rebuild would: a second
 the file has never had, so even second-grained stamps see it change.
*>
fn void touch(String folder, String probe, Time_t when = 1_000_000_000)
{
	String file = string::tformat("%s/%s", folder, probe);
	if (catch err = file::set_modified_time(file, when)) test::@check(false, "'%s' was not touched: %s", file, err);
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

alias GreetFn = fn int();
alias CountFn = fn int(int);

struct TestApi
{
	GreetFn greet;
	CountFn count;
}

const String GREET = "magic::tests::gems::TestApi.greet";
const String COUNT = "magic::tests::gems::TestApi.count";

fn int default_greet() => 1;
fn int default_count(int x) => x;
fn int gem_greet() => 2;

fn TestApi defaults() => { &default_greet, &default_count };

macro @with_apis(; @body(Apis* registry))
{
	Apis registry;
	registry.init();
	defer registry.free();
	@body(&registry);
}
