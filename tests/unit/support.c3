<*
 Shared by the unit tests. The test runner gives every test its own heap
 allocator, so nothing a test allocates may outlive it: a test owns its
 `Heard`, frees it before it ends, and a logger only writes to a `Heard`
 while one is listening.
*>
module magic::tests::support;
import std::io, std::os, std::collections::list, magic;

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

<*
 Run the body with a fresh, empty folder of the test's own under the system
 temp folder, deleted after. A folder that cannot be made fails the test.
*>
macro @with_temp_folder(String name; @body(String folder))
{
	@pool()
	{
		Path? temp = path::temp_directory(tmem);
		if (catch err = temp)
		{
			test::@check(false, "no temp directory: %s", err);
			return;
		}
		String folder = string::tformat("%s/%s", temp, name);
		remove_tree(folder); // Left over from an earlier run, or nothing.
		if (catch err = path::mkdir(folder, recursive: true))
		{
			test::@check(false, "'%s' was not created: %s", folder, err);
			return;
		}
		defer remove_tree(folder);
		@body(folder);
	};
}

<* Removes `dir` and everything in it; nothing there is not a failure. *>
fn void remove_tree(String dir)
{
	if (try tree = path::tnew(dir)) (void)path::rmtree(tree);
}

<* Write `text` to `file`, failing the test if it cannot. *>
fn void write_file(String file, String text)
{
	if (catch err = file::save(file, text)) test::@check(false, "'%s' was not written: %s", file, err);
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

<*
 Run the body with `app` open on `args` and a ledger of the test's own in
 use, so the app's books are the test's alone; the app is closed after.
*>
macro @with_app(String[] args, app::Hooks hooks = null; @body(App* app))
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

<* A command line with no options: the default gem folder, `Gems`, is not there where the tests run. *>
const String[] NO_GEMS = { "app" };

<* The test program's own code: every test function lies in it. *>
fn void* this_library() => library::base_of((void*)&this_library);

<*
 Another loaded library: the C library's, found at run time so no stub in this
 program answers for it. Fails the test if there is none to find.
*>
fn void* another_library()
{
	$switch:
		$case env::LINUX:
			String library = "libc.so.6";
			String symbol = "printf";
		$case env::DARWIN:
			String library = "/usr/lib/libSystem.B.dylib";
			String symbol = "printf";
		$case env::WIN32:
			String library = "kernel32.dll";
			String symbol = "GetTickCount";
		$default:
			String library = "";
			String symbol = "";
	$endswitch
	void* base = library_of_symbol(library, symbol);
	if (!base) test::@check(false, "no second library found in '%s'", library);
	return base;
}

<* The base of `library`, found through one of its symbols; null if it does not load. *>
fn void* library_of_symbol(String library, String symbol) => @pool()
{
	DylibHandle? handle = os::dlopen_try(library.zstr_tcopy(), { .resolve_now = true });
	if (catch handle) return null;
	defer handle.close();
	void*? address = os::dlsym_try(handle, symbol.zstr_tcopy());
	if (catch address) return null;
	return library::base_of(address);
}
