# Magic (C3 prototype)

This branch rewrites the Magic engine from C into [C3](https://c3-lang.org), built
and tested with **c3c 0.8.7** and **SDL 3.4.16**.

```
project.json            targets: magic-qa, magic-tests, and one per gem
build.sh                builds the QA app, runs the unit tests, builds every gem
src/magic/              the engine core (module magic::*)
gems/template/          a gem to copy from
gems/filelog/           console + file logging (replaces the C++ spdlog gem)
gems/SDL/sdl3.c3        the slice of SDL3 the SDL gems bind to
gems/SDL/{base,platform,gpu}
tests/unit/             @test functions, run by `c3c test magic-tests`
tests/qa/qa.c3          the QA app
```

## Building

```sh
./build.sh                                   # SDL3 installed system-wide
SDL3_LIB_DIR=/opt/sdl3/lib ./build.sh        # SDL3 somewhere else
./build.sh --no-sdl                          # skip the SDL gems

cd build && ./magic-qa --name Demo --window 1280 720 0
```

Or target by target: `c3c build magic-qa`, `c3c test magic-tests`,
`c3c build SDL_platform -L <sdl3 lib dir>`. Gems land in `build/Gems`, the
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
| `MG_REGISTER_GEM_SLOT(gs_platform_setup)` stringizing, one per slot | `PlatformApi` / `RenderApi` structs of function pointers; `gems::register_api(&api)` walks `::members` and names each slot `PlatformApi.setup` |
| `MG_GEM_FILL_SLOTS(MG_GEM_FILL_SLOT(...))` + `mg_lib_symbols` export | `gems::@fills((PlatformApi){ .setup = &my_setup })`: reflection lists the entries a gem set |
| `MG_PROVIDE_GEM(...)` | `gems::describe(...)` with named, defaulted arguments |
| `mg_match_cmd` strcmp chain | a command's name is its `CmdCode` name in lower case; add an enum value and the parser knows it |
| `mg_alloc(count, size, TAG)` / `mg_free(ptr, TAG)` | `memory::allocator(TAG)` is a std `Allocator`; hand it to any container and its traffic is booked under that tag |
| `mg_use_allocator` | `memory::use_backing(allocator)` |
| `mg_box` payloads + a 256-slot payload ring in the SDL gem | `Event` carries an `EventData` union by value; nothing to box or keep alive |
| `MG_ASSERT` / `MG_ASSERT_RETURN_IF` | `<* @require ... *>` contracts for programmer errors; `log::@check` where the failure should reach the log first |
| `MG_INFO(...)` etc. | `log::info(...)` macros with `@format` checking and call-site file/line |
| `#if` platform blocks | `env::WIN32`, `$feat(...)`, and std's portable `os::dlopen`, `path::ls`, `file::load` |
| manual init/free pairs | `defer` (see the tests, the gem loader and `app::run`) |
| `byte_list` reload state | `List{char}*` |

## Gems and shared state

The core is compiled into the host and into every gem, so types and code are
identical on both sides. State must not be duplicated, so every module reaches
its state through a pointer (`log::current()`, `memory::current()`, ...). Before
any gem code runs, the loader calls the gem's own `GemDesc.bind_host` with a
`gems::Host` holding the host's pointers.

Gems link with `-Bsymbolic` (set in `project.json`). The host executable exports
its symbols, and without it a gem's references would be resolved partly to the
host's copies and partly to its own, splitting its state. `-Bsymbolic` is an
ELF flag; on macOS and Windows the gem targets need that `link-args` line removed.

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
- Gem ABI is 3. `mg_gem_describe` returns `void*` (a `GemDesc*`): c3c 0.8.7
  crashes generating C headers for the engine types otherwise.

## Verified here

- `c3c test magic-tests`: 39 tests pass (memory accounting, log, events,
  commands, reflected slots, input, files, ids, app lifecycle).
- QA run with all five gems on SDL's offscreen video driver: gems load in
  dependency order, the window opens, events reach the app, a template gem
  hot-swaps (`QA_RELOAD=30`), and on close every byte allocated is freed.
- The GPU gem builds and handles a missing device. It has not drawn on a real
  GPU (none here), and nothing has been built on Windows or macOS.

## Known sharp edges

Reloading a gem that has handed a function pointer to someone else (filelog's
logger, SDL_base's memory functions) is unsafe unless its reload hooks undo
that first. The C engine has the same limitation.
