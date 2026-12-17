module magic::tests::reload;
import std::os, std::collections::list, magic;

fn void quiet_logger(LogLevel level, String file, int line, String message) {}
<* @param [&in] evt *>
fn bool a_listener(void* listener, void* sender, Event* evt) => false;
<* @param [&in] cmd *>
fn bool a_command(void* listener, Cmd* cmd) => false;
fn int a_replacement() => 1;

alias IntFn = fn int();

<* The image this test program is: everything above lies in it. *>
fn void* this_image() => image::base_of((void*)&quiet_logger);

<* Another image: libc's, looked up at run time so no stub in this program answers for it. *>
fn void* another_image()
{
	$if env::LINUX:
		DylibHandle? libc_handle = os::dlopen_try("libc.so.6", { .resolve_now = true });
		if (catch libc_handle) return null;
		defer libc_handle.close();
		void*? printf_address = os::dlsym_try(libc_handle, "printf");
		if (catch printf_address) return null;
		return image::base_of(printf_address);
	$else
		return null;
	$endif
}

fn void code_is_placed_in_its_image() @test
{
	void* base = this_image();
	test::eq(base != null, true);
	test::eq(image::base_of((void*)&a_listener), base);
	test::eq(image::holds(base, (void*)&a_command), true);
	test::eq(image::base_of(null), null);
	test::eq(image::holds(null, (void*)&a_command), false);
	$if env::LINUX:
		void* libc_base = another_image();
		test::eq(libc_base != null && libc_base != base, true);
		test::eq(image::holds(libc_base, (void*)&a_command), false);
	$endif
}

fn void loggers_from_an_image_are_forgotten() @test
{
	Log log;
	log.init();
	defer log.free();
	log.loggers.push(&quiet_logger);
	test::eq(log.forget_image(another_image()), 0);
	test::eq(log.forget_image(this_image()), 1);
	test::eq(log.loggers.len(), 0);
}

fn void listeners_from_an_image_are_forgotten() @test
{
	EventRegistry registry;
	registry.init();
	defer registry.free();
	events::use(&registry);
	defer events::use(null);
	events::listen(WINDOW_RESIZED, null, &a_listener);
	events::listen(WINDOW_CLOSED, null, &a_listener);
	events::listen_any(null, &a_listener);
	test::eq(registry.forget_image(another_image()), 0);
	test::eq(registry.forget_image(this_image()), 3);
	test::eq(registry.catch_all.len(), 0);
	test::eq(registry.by_code[EventCode.WINDOW_RESIZED.ordinal].len(), 0);
}

fn void commands_from_an_image_are_forgotten() @test
{
	CmdRegistry registry;
	registry.init();
	defer registry.free();
	commands::use(&registry);
	defer commands::use(null);
	commands::bind(HELP, null, &a_command);
	test::eq(registry.forget_image(another_image()), 0);
	test::eq(registry.forget_image(this_image()), 1);
	test::eq(registry.bindings.len(), 0);
}

fn void slots_holding_code_from_an_image_fall_back() @test
{
	SlotRegistry registry;
	gems::use_slots(&registry);
	defer gems::use_slots(null);
	defer gems::clear_slots();

	// The fallback lives in no image at all here, so only the replacement is swept.
	IntFn slot = (IntFn)(void*)1;
	gems::register_slot("Test.slot", (void**)&slot, (void*)1);
	slot = &a_replacement;
	test::eq(gems::reset_slots_in_image(another_image()), 0);
	test::eq(gems::reset_slots_in_image(this_image()), 1);
	test::eq((void*)slot, (void*)1);
}

fn void gems_hot_reload_unless_they_say_otherwise() @test
{
	test::eq(gems::describe("hot", "1.0", "", "").reload, ReloadKind.HOT);
	test::eq(gems::describe("warm", "1.0", "", "", reload: WARM).reload, ReloadKind.WARM);
}

usz started;
usz exited;

fn void on_exit() => exited++;
fn void on_start() => started++;

fn void start_then_warm_reload_once()
{
	started++;
	App* app = app::instance();
	if (app.warm_reloads == 0) app::request_warm_reload(app, "the test asked for one");
}

fn void a_warm_reload_closes_and_opens_the_app_again() @test
{
	started = exited = 0;
	App* a = app::open({ "app", "--name", "Warm", "--dirs", ".", "", "Assets" }, { .on_start = &on_start, .on_exit = &on_exit });
	app::request_warm_reload(a, "the test asked for one");
	test::eq(a.state, AppState.RELOADING);
	bool? running = app::pump(a);
	if (catch err = running)
	{
		test::@check(false, "the frame failed: %s", err);
		return;
	}
	test::eq(running, false);

	a = app::warm_reload(a);
	defer app::close(a);
	test::eq(a.state, AppState.RUNNING);
	test::eq(a.warm_reloads, 1u);
	test::eq(a.name, "Warm"); // The command line was parsed again.
	test::eq(started, (usz)2);
	test::eq(exited, (usz)1);
}

fn void run_carries_on_after_a_warm_reload() @test
{
	started = exited = 0;
	int code = app::run({ "app", "--dirs", ".", "", "Assets" }, { .on_start = &start_then_warm_reload_once, .on_exit = &on_exit });
	test::eq(code, 0);
	test::eq(started, (usz)2);
	test::eq(exited, (usz)2);
	test::eq(app::instance().state, AppState.UNINITIALIZED);
	test::eq(app::instance().warm_reloads, 0u);
	test::eq(memory::usage().total.live(), 0);
}

fn void a_warm_reload_is_only_for_a_running_app() @test
{
	app::request_warm_reload(null, "nothing is open");
	test::eq(app::instance().state, AppState.UNINITIALIZED);
}
