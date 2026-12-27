# Magic

Magic is a small game engine built around **gems**: plugins that load at run
time and can be rebuilt and reloaded while the game is running. The core is
tiny. Windows, input, rendering and logging all live in gems, and you swap a
gem without touching the engine.

It is written in [C3](https://c3-lang.org) and uses [SDL 3](https://libsdl.org)
for its platform and GPU gems.

## Why Magic

- **Fast.** No virtual machine, no garbage collector, no hidden allocations.
  Every allocation goes through a tagged allocator, so you can see what each
  part of the engine uses and the app checks on exit that everything was freed.
  Events carry their data by value, and a frame does only the work you give it.
- **Modular.** Everything beyond the core is a gem: a shared library that
  describes itself, lists the gems it needs, and implements whichever engine
  functions it provides. Don't want SDL? Write a different platform gem. Want
  file logging? Drop the `filelog` gem in the gem folder.
- **Easy.** Change a gem, rebuild it, and the running app picks it up within
  half a second. No restart, no lost state. A gem that cannot be swapped in
  place restarts the app instead. The code is plain structs and methods, with
  contracts on every function saying what it reads and writes.

## How it works

```
 ┌───────────── App ──────────────┐
 │ log · events · commands        │    your program (app::Hooks)
 │ platform · renderer · input    │◀── on_start, on_update, on_event, ...
 │ gem loader ── file watcher     │
 └───────┬────────────────────────┘
         │ loads, reloads, unloads
   ┌─────┴─────┬────────────┬──────────┐
 SDL_base  SDL_platform  SDL_gpu    filelog  ...
```

- **The App** owns everything: the log, the event and command registries, the
  platform, the renderer, the input history and the gem loader. Your program
  implements the hooks it needs, and the app calls them each frame.
- **Gems** implement **Apis**: the platform and renderer are tables of function
  pointers, and a gem supplies the ones it implements. The rest keep their
  defaults. Time and files default to the standard library, so the engine runs
  with no gems at all.
- **The frame:** read the clock, queue the platform's events, update input,
  draw, call `on_update` and the fixed 60 Hz steps, deliver the queued events,
  then check whether any gem file changed.
- **Reloads.** A *hot* reload swaps one gem while the app runs, handing its
  state from the old copy to the new one. A *warm* reload is for gems that hold
  things outside the engine (a window, a GPU device). It closes the whole app,
  frees everything, and opens it again with the same command line.

A program on top of the engine:

```c3
import magic;

struct Game (app::Hooks)
{
	int jumps;
}

fn void Game.on_update(&self, App* app, Millis dt) @dynamic
{
	if (app.input.is_key_pressed(SPACE)) self.jumps++;
}

fn int main(String[] args)
{
	Game game;
	App app;
	return app.run(args, &game);
}
```

A gem:

```c3
module my_gem;
import magic;

fn void on_load(App* owner) => log::info("Hello from my gem!");

fn void* describe(void* log, void* memory) @export("mg_gem_describe")
{
	static gems::Desc desc;
	desc = gems::describe(log, memory, "my_gem", "1.0", "Says hello", "Me", hooks: { .on_load = &on_load });
	return &desc;
}
```

`gems/template` is a fuller starting point.

## Running it

You need [c3c](https://github.com/c3lang/c3c/releases) 0.8.x and SDL 3.

```sh
./build.sh                                 # build everything and run the tests
SDL3_LIB_DIR=/path/to/sdl3/lib ./build.sh  # if SDL 3 is not installed system-wide
./build.sh --no-sdl                        # skip the SDL gems

cd build && ./magic-qa --name Demo --window 1280 720 windowed
```

`magic-qa` is the test app. It runs with every gem in `build/Gems`, logs what
it hears, and checks on exit that the loop ran and memory balanced. Rebuild a
gem while it runs (`c3c build template`) and watch it reload.

Command-line options come from the `CLI` gem: `--name <name>`,
`--window <width> <height> <windowed|fullscreen>`, `--fps [seconds]` to log
the frame rate, `--help`. Each also has a one-letter form (`-n`, `-w`, `-f`,
`-h`). The folders an app uses (`app.dirs`: root, gems, assets) are the
program's to set, in `on_init`.

Build flags (`-D NAME`): `MAGIC_LOG_DEBUG`, `MAGIC_LOG_TRACE` and
`MAGIC_LOG_QUIET` set the log level. `MAGIC_HOT_RELOAD_GEMS` keeps gem
reloading on in release builds; it is always on in debug builds. `MAGIC_GPU_DEBUG`, given to the
`SDL_gpu` gem, turns on the GPU driver's validation layers.

## Project layout

```
src/magic/          the engine core, one folder per module:
  app/              the app, its main loop and the hooks your program implements
  chrono/           time, dates and frames
  commands/         commands, from the command line or anywhere else
  events/           events and who listens to them
  gems/             describing, loading, reloading and watching gems
  graphics/         the render Api table
  input/            key, button and axis codes, and input history
  library/          which loaded library an address lies in
  log/              logging
  maths/            shared maths types
  memory/           tagged allocators and the books they keep
  platform/         the window, input, time and files, and their Api table
  random/           random numbers and unique IDs
gems/               SDL (base, platform, gpu), CLI, filelog, template
tests/unit/         unit tests (c3c test magic-tests), in the same folders as src/magic
tests/integration/  tests that load real gems and work on real files (c3c test magic-integration)
tests/gems/         small gems the integration tests load
tests/qa/           the magic-qa app
project.json        build targets
build.sh            builds everything and runs the tests
```

A module is a folder, and each file in it holds one type or one concern:
`gems/loader.c3` is the `Loader`, `gems/watcher.c3` the file watcher. A test
file is named after the file it tests: `tests/unit/gems/watcher_test.c3`.

## Contributing

1. Branch from the main development branch, and keep each change to one topic.
2. Run `./build.sh`. It must build without warnings and every test must pass.
3. New behaviour comes with unit tests in `tests/unit`:
   - one behaviour per test, written as arrange / act / assert;
   - only through the public API: never make something public just to test it;
   - one unit per test, with no files, libraries or network: stand in for the
     platform by setting entries of its Api table;
   - no tests of defaults, and nothing changed in the engine to suit a test;
   - a test must fail if the behaviour breaks. A test that cannot fail
     doesn't belong.

   What can only be shown with a real gem library or a real file goes in
   `tests/integration`.
4. Code style:
   - State lives in structs with methods; module-level functions are for things
     with no instance (logging, pure helpers).
   - Names don't repeat their module: `events::Registry`, not `EventRegistry`.
   - A new type goes in its module's folder, in a file of its own or beside
     the type it belongs with.
   - Every function says what it does to its pointers with `@param [&in]`,
     `[&out]` or `[&inout]` (`&` means it must not be null). A pointer that may
     be null gets no `&`, and the code handles the null.
   - Optionals and faults are always handled where they come back: never `!!`.
   - Clean up with `defer` next to whatever needs cleaning up.
5. A new gem starts as a copy of `gems/template`, with a target in
   `project.json` and a line in `build.sh`. Whatever `on_load` registers,
   `on_unload` unregisters.
