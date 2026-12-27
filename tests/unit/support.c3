<*
 Shared by the unit tests. The test runner gives every test its own heap
 allocator, so nothing a test allocates may outlive it: a test owns its
 `Heard`, frees it before it ends, and a logger only writes to a `Heard`
 while one is listening.
*>
module magic::tests::support;
import std::collections::list, libc, magic;

<* What the loggers heard while one test ran, copied to the heap. *>
struct Heard
{
	List{String} messages;
}

<* @param [&inout] self *>
fn void Heard.init(&self) => self.messages.init(mem);

<*
 Keep a copy: log::write hands its loggers a message from its own @pool.

 @param [&inout] self
*>
fn void Heard.add(&self, String message) => self.messages.push(message.copy(mem));

<* @param [&inout] self *>
fn void Heard.free(&self)
{
	foreach (message : self.messages) message.free(mem);
	self.messages.free();
}

<* @param [&in] self *>
fn sz Heard.len(&self) => self.messages.len();

<*
 The message at `index`, or "" past the end.

 @param [&in] self
*>
fn String Heard.at(&self, sz index) => index >= 0 && index < self.messages.len() ? self.messages[index] : "";

<*
 How many messages contain `text`.

 @param [&in] self
*>
fn sz Heard.count(&self, String text)
{
	sz count;
	foreach (message : self.messages) if (message.contains(text)) count++;
	return count;
}

<* The running test's `Heard`, while `@with_heard_log` listens. *>
Heard* listening @private;

fn void hear(log::Level level, String file, int line, String message) @private
{
	if (listening) listening.add(message);
}

<* Run the body with a log of the test's own in use and `heard` keeping every message written to it. *>
macro @with_heard_log(; @body(Heard* heard))
{
	Heard heard;
	heard.init();
	defer heard.free();
	listening = &heard;
	defer listening = null;

	@reset_ambient_after_test();
	Log heard_log;
	heard_log.init();
	defer heard_log.free();
	heard_log.register(&hear);
	log::use(&heard_log);
	defer log::use(null);

	@body(&heard);
}

fn void no_setup() {}

<* Puts the ambient log and memory books back to their defaults. *>
fn void reset_ambient() @private
{
	memory::use(null);
	log::use(null);
}

<*
 For a test that points the ambient log or memory books at its own: puts
 them back even if the test fails, which skips its defers, so a failure does
 not take every later test down with it.
*>
macro @reset_ambient_after_test() => test::@setup(&no_setup, &reset_ambient);

<* App hooks that count what they hear, for the app tests. *>
struct CountingHooks (app::Hooks)
{
	usz inits;
	usz starts;
	usz events;
	usz updates;
	usz fixed_updates;
	usz exits;
	String name_on_init;        // If set, on_init names the app this.
	bool warm_reload_on_start;  // If set, the first on_start asks for a warm reload.
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void CountingHooks.on_init(&self, App* app) @dynamic
{
	self.inits++;
	app.dirs.gem_folder = ""; // No gems: nothing is read from disk.
	if (self.name_on_init) app.name = self.name_on_init;
}

<*
 @param [&inout] self
 @param [&inout] app
*>
fn void CountingHooks.on_start(&self, App* app) @dynamic
{
	self.starts++;
	if (self.warm_reload_on_start && app.warm_reloads == 0) app.request_warm_reload("the test asked for one");
}

<*
 @param [&inout] self
 @param [&in] app
 @param [&in] evt
*>
fn void CountingHooks.on_event(&self, App* app, void* sender, Event* evt) @dynamic => self.events++;

<*
 @param [&inout] self
 @param [&in] app
*>
fn void CountingHooks.on_update(&self, App* app, Millis dt) @dynamic => self.updates++;

<*
 @param [&inout] self
 @param [&in] app
*>
fn void CountingHooks.on_fixed_update(&self, App* app, Millis dt) @dynamic => self.fixed_updates++;

<*
 @param [&inout] self
 @param [&in] app
*>
fn void CountingHooks.on_exit(&self, App* app) @dynamic => self.exits++;

<* A program that does nothing but leave the app without a gem folder, so opening it reads nothing from disk. *>
struct NoGems (app::Hooks) { char unused; }

<* @param [&inout] app *>
fn void NoGems.on_init(&self, App* app) @dynamic => app.dirs.gem_folder = "";

NoGems no_gems;

<*
 Run the body with `app` open on `args` and a ledger of the test's own in
 use, so the app's books are the test's alone; the app is closed after.
 Without hooks of its own, the app runs `no_gems`.
*>
macro @with_app(String[] args, app::Hooks hooks = &no_gems; @body(App* app))
{
	@reset_ambient_after_test();
	Ledger ledger;
	memory::use(&ledger);
	defer memory::use(null);
	App app;
	app.open(args, hooks);
	defer app.close();
	@body(&app);
}

<* A command line with no options. *>
const String[] NO_OPTIONS = { "app" };

<* The test program's own code: every test function lies in it. *>
fn void* this_library() => library::base_of((void*)&this_library);

<*
 Another loaded library: the C library's, found from the address of one of its
 functions, so nothing is opened to find it. Fails the test if that address
 lies in this program (a statically linked C library).
*>
fn void* another_library()
{
	void* base = library::base_of((void*)&libc::malloc);
	if (!base || base == this_library()) test::@check(false, "the C library is not a second library here");
	return base;
}
