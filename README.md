# Magic (C3 prototype)

This branch rewrites the Magic engine from C into [C3](https://c3-lang.org), built
and tested with **c3c 0.8.7** and **SDL 3.4.16**.

```
project.json            targets: magic-qa, magic-tests, the test gems, and one per gem
build.sh                builds the QA app and test gems, runs the unit tests, builds every gem
src/magic/              the engine core (module magic::*)
gems/template/          a gem to copy from
gems/filelog/           console + file logging (replaces the C++ spdlog gem)
gems/SDL/sdl3.c3        the slice of SDL3 the SDL gems bind to
gems/SDL/{base,platform,gpu}
tests/unit/             @test functions, run by `c3c test magic-tests`
tests/gems/             probe gems the reload tests load (built into build/TestGems)
tests/qa/qa.c3          the QA app: runs until its window closes
```

## The app

Everything hangs off one `App`. It owns the log, the event, command and slot
registries, the gem loader, the platform, the renderer and the input history,
and everything is done through a method on one of them:

```c3
fn int main(String[] args)
{
	App app;
	return app.run(args, { .on_update = &update });
}

fn void update(App* app, Millis dt)
{
	if (app.input.is_key_pressed(SPACE)) app.events.queue(app, { .code = APP_REQUEST_EXIT });
}
```

`app.events.listen(...)`, `app.cmds.bind(...)`, `app.slots.register_api(...)`,
`app.gems.find("filelog")`, `app.platform.read_text(...)`: app callbacks and gem
hooks are all handed the `App*`. C3 has no classes or static methods, so a
type's methods sit in its module next to it, and what has no instance stays a
module function: the logging macros (`log::info`), `memory::allocator(TAG)`, the
`current()` accessors for the two pieces of ambient state (the log and the
memory ledger), and pure helpers. An open app is pointed at by its registries
and gems, so it is opened where it will stay and never copied.

Each frame, `App.pump` advances the clock, queues platform events, pumps the
platform, updates input, draws, runs `on_update` and the fixed steps, fires the
queued events and, last, pumps the gem loader, whose watcher reloads changed
gems between frames.

## Building

```sh
./build.sh                                   # SDL3 installed system-wide
SDL3_LIB_DIR=/opt/sdl3/lib ./build.sh        # SDL3 somewhere else
./build.sh --no-sdl                          # skip the SDL gems

cd build && ./magic-qa --name Demo --window 1280 720 0
```

Or target by target: `c3c build magic-qa`, `c3c build probe-hot`,
`c3c build probe-warm`, then `c3c test magic-tests` (the reload tests load the
probes), and `c3c build SDL_platform -L <sdl3 lib dir>`. Gems land in `build/Gems`, the
default gem folder for a QA run started in `build/`.

Feature flags (`-D NAME` or `"features"` in project.json):
`MAGIC_LOG_DEBUG`, `MAGIC_LOG_TRACE`, `MAGIC_LOG_QUIET`, `MAGIC_HOT_RELOAD_GEMS`, `DEBUG_MAGIC`.
Assertions and the close-time leak check follow C3's safe mode, so they are
on in debug builds and gone with `-O3`.

## How the C maps onto C3

| C engine | C3 port |
| --- | --- |
| `mg_buffer` / minted `mg_*_array`, `mg_*_list`, `mg_iter` | `std::collections::List{T}`, fixed arrays, slices, `foreach` |
| `mg_str` / `mg_str_view` | `String` (a slice), `copy`/`free` with an allocator, `string::tformat` in an `@pool` |
| `MG_DEFINE_ENUM` X-macro + name tables | plain enums; names by reflection (`%s`, `KeyCode::names`) |
| `MG_REGISTER_GEM_SLOT(gs_platform_setup)` stringizing, one per slot | `PlatformApi` / `RenderApi` structs of function pointers; `app.slots.register_api(&api)` walks `::members` and names each slot `PlatformApi.setup` |
| `MG_GEM_FILL_SLOTS(MG_GEM_FILL_SLOT(...))` + `mg_lib_symbols` export | `gems::@fills((PlatformApi){ .setup = &my_setup })`: reflection lists the entries a gem set |
| `MG_PROVIDE_GEM(...)` | `gems::describe(...)` with named, defaulted arguments |
| `mg_match_cmd` strcmp chain | a command's name is its `CmdCode` name in lower case; add an enum value and the parser knows it |
| `mg_alloc(count, size, TAG)` / `mg_free(ptr, TAG)` | `memory::allocator(TAG)` is a std `Allocator`; hand it to any container and its traffic is booked under that tag |
| `mg_use_allocator` | `memory::current().use_backing(allocator)` |
| `mg_box` payloads + a 256-slot payload ring in the SDL gem | `Event` carries an `EventData` union by value; nothing to box or keep alive |
| `MG_ASSERT` / `MG_ASSERT_RETURN_IF` | `<* @require ... *>` contracts for programmer errors; `log::@check` where the failure should reach the log first |
| `MG_INFO(...)` etc. | `log::info(...)` macros with `@format` checking and call-site file/line |
| `#if` platform blocks | `env::WIN32`, `$feat(...)`, and std's portable `os::dlopen`, `path::ls`, `file::load` |
| manual init/free pairs | `defer` (see the tests, the gem loader and `App.run`) |
| free functions over module globals (`mg_app_*`, `mg_events_*`, ...) | methods on the types that own the state: `App`, `EventRegistry`, `CmdRegistry`, `SlotRegistry`, `GemLoader`, `Platform`, `Renderer`, `InputHistory`, `Log`, `Ledger` |
| `byte_list` reload state | `List{char}*` |
| `const T*` parameters, comments saying who writes what | `@param [&in]` / `[&out]` / `[&inout]` contracts, read-only (`[in]`) unless the function writes. `&` marks a pointer that must not be null; a pointer that may be null has no `&`, and the code handles its null case. No `!!` anywhere: every fault and null is handled where it arises |
| fault codes in comments | `@return? NOT_A_GEM, WRONG_ABI` etc. on functions that return optionals |

## Gems and shared state

The core is compiled into the host and into every gem, so types and code are
identical on both sides. State must not be duplicated. Almost all of it lives
in the `App`, which gem hooks are handed. The two pieces of ambient state, the
log and the memory ledger, are reached through a pointer (`log::current()`,
`memory::current()`). Before any gem code runs, the loader calls the gem's own
`GemDesc.bind_host` with a `gems::Host` holding the host's two pointers.

Gems link with `-Bsymbolic` (set in `project.json`). The host executable exports
its symbols, and without it a gem's references would be resolved partly to the
host's copies and partly to its own, splitting its state. `-Bsymbolic` is an
ELF flag; on macOS and Windows the gem targets need that `link-args` line removed.

## Reloading gems

With hot reload on (debug builds, or `-D MAGIC_HOT_RELOAD_GEMS`), gems are
opened from numbered copies, so their files can be rebuilt while the app runs,
and the loader's `GemWatcher` reloads a gem whenever its file changes. The app
pumps it at the end of every frame. It polls every 250 ms and acts on a change
only once the file has held still for another 250 ms, so a build still writing
the file is left to finish. Stamps come from the platform's `modified_time`
slot (nanoseconds from SDL, whole seconds from the standard library); when that
slot changes hands, the watcher takes a new baseline rather than compare stamps
from two clocks. `app.gems.watcher.enabled` turns it off.

`gem.reload()` (or `app.gems.reload_all()`) reloads by hand. Either way a gem
reloads one of two ways, and the call answers which:

- **Hot** (`ReloadKind.HOT`, the default). The gem's image is swapped while the
  app runs: `on_reload` (write state to carry over) → `on_unload` → new image →
  `on_load` → `on_reloaded` (read it back). A gem whose `on_unload` cleans up
  after itself reloads correctly with no extra work.
- **Warm** (`ReloadKind.WARM`). For anything that cannot be swapped in place: a
  gem that says `reload: WARM` in `gems::describe`, or a gem another loaded gem
  requires. The loader calls `App.request_warm_reload`. At the end of the frame
  the loop closes the app, then opens it again with the same command line and
  callbacks:
  1. every gem unloads;
  2. every engine allocation is freed and the leak check runs;
  3. the gems load fresh from disk and the loop starts over.

  The app's own globals carry over. `App.warm_reloads` tells `on_init` and
  `on_start` they are running again after a warm reload. The three SDL gems are
  `WARM`: SDL holds pointers into `SDL_base`, and the window and GPU device live
  outside the engine.

Before a gem is unmapped, the loader looks for anything it left registered that
points into its code: loggers, event listeners, command bindings and slots. It
uses `image::base_of`, which wraps `dladdr` (or `GetModuleHandleEx` on Windows).
It drops what it finds and warns, naming the gem. That turns a forgotten
unregister into a log line instead of a crash.

## Behaviour that changed on purpose

- **Fixed update units.** `MG_FIXED_DT` was `1/60` while frame time is in
  milliseconds, so the C loop ran about a thousand fixed updates per frame.
  `chrono::FIXED_DT` is `1000/60` ms. The first frame's delta is 0, not the time since start.
- `timestamp_ns` is `ms * 1e6` (it was `* 1000`).
- Numbers on the command line parse with std's `String.to_uint()` etc. That also
  accepts surrounding spaces and `0x`/`0b`/`0o` prefixes.
- Time and file slots default to the C3 standard library, not to doing
  nothing: `create_dir`, `delete_dir`, recursive `read_dir`, random numbers and
  IDs were NOT IMPLEMENTED stubs in C and work now. The window slots still
  default to nothing, so with no platform gem the app stops after one frame.
- The log has no 15-logger cap. Digit keys are `NUM_0`..`NUM_9`, because enum
  values cannot start with a digit.
- The spdlog gem (C++) is replaced by `filelog`, which writes the same
  `<root>/logs/<name>.log` with std I/O.
- Gem ABI is 5 (`GemDesc.reload` was added, and hooks take a writable `App*`). `mg_gem_describe` returns `void*` (a `GemDesc*`): c3c 0.8.7
  crashes generating C headers for the engine types otherwise.

## Verified here

- `c3c test magic-tests`: 55 tests pass in debug, with `-O3`, and with
  `-O3 -D MAGIC_HOT_RELOAD_GEMS` (memory accounting, log, events, commands,
  reflected slots, input, files, ids, app lifecycle, the reload sweep, the
  file watcher, and reloading real gems). The probe gems in `tests/gems` are
  reloaded for real, from copies in a folder of the test's own:
  - `probe-hot` hot reloads, carrying state across.
  - The sweep drops the listener it leaves behind on purpose, and the loader
    names the gem.
  - Reloading `probe-warm` restarts the app with every gem loaded fresh.
  - Changing a probe's file makes the watcher hot reload `probe-hot` once the
    change settles, and warm reload the app for `probe-warm`.
  - A disabled watcher, or a platform gem bringing its own clock, reloads nothing.
- QA run with all five gems on SDL's offscreen video driver: gems load in
  dependency order, the window opens, events reach the app, and on exit every
  byte allocated has been freed. Rebuilding `template` while the app runs hot
  reloads it; rebuilding `SDL_gpu` warm reloads the app with a new window, and
  memory balances at the reload and at exit.
- The GPU gem builds and handles a missing device. It has not drawn on a real
  GPU (none here), and nothing has been built on Windows or macOS.

## Known sharp edges

- A hot reload carries only what `on_reload` writes. A gem with state outside
  the engine that it cannot hand over should be `reload: WARM`.
- The sweep only covers the engine's own registries. A pointer a gem hands to a
  C library (SDL's memory and log callbacks, for example) cannot be seen, which
  is why such gems are `WARM`.
