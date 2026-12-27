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
 │ log · events · command line    │    your program (app::Hooks)
 │ platform · renderer · input    │◀── on_start, on_update, on_event, ...
 │ gem loader ── file watcher     │
 └───────┬────────────────────────┘
         │ loads, reloads, unloads
   ┌─────┴─────┬────────────┬──────────┐
 SDL_base  SDL_platform  SDL_gpu    filelog  ...
```

- **The App** owns everything: the memory books, the log, the event registry,
  the command line, the platform, the renderer, the input history and the gem
  loader. Your program implements the hooks it needs, and the app calls them
  each frame.
- **Nothing is global.** There is no engine state outside an app: whatever
  logs, allocates or reads a file is handed what it does it with
  (`app.log`, `app.memory`, `app.platform`). Two apps in one process share
  nothing.
- **Gems** implement **Apis**: the platform and renderer are tables of function
  pointers, and a gem supplies the ones it implements. The rest keep their
  defaults. Time, files and library loading default to the standard library,
  so the engine runs with no gems at all. Each function is handed the
  `Platform` or `Renderer` it is called on, where a gem keeps its own state.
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

fn void on_load(App* owner, void** state) => owner.log.info("Hello from my gem!");

fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
	return gems::describe(desc, abi, "my_gem", "1.0", "Says hello", "Me", hooks: { .on_load = &on_load });
}
```

`gems/template` is a fuller starting point.

## Running it

You need [c3c 0.8.7](https://github.com/c3lang/c3c/releases/tag/v0.8.7) and SDL 3.
Older 0.8 compilers do not build it; CI uses exactly that version.

```sh
./build.sh                                 # build everything and run the tests
SDL3_LIB_DIR=/path/to/sdl3/lib ./build.sh  # if SDL 3 is not installed system-wide
./build.sh --no-sdl                        # skip the SDL gems
./build.sh template                        # rebuild just that gem

cd build && ./magic-qa --name Demo --window 1280 720 windowed
```

`magic-qa` is the test app. It runs with every gem in `build/Gems`, logs what
it hears, and checks on exit that the loop ran and memory balanced. Rebuild a
gem while it runs (`./build.sh template`) and watch it reload.

Command-line options:

| Option | What it does |
| --- | --- |
| `--help`, `-h` | list the options |
| `--name <name>`, `-n` | name the app |
| `--window <width> <height> <windowed\|fullscreen>`, `-w` | size the window |
| `--dirs <root> <gems> <assets>`, `-d` | choose the folders |
| `--fps [seconds]`, `-f` | log the frame rate |
| `--frame-cap <frames per second>` | hold the loop to a frame rate; without it the loop runs flat out |
| `--render-backend <vulkan\|d3d12\|metal\|...>` | choose what the renderer draws with; without it the renderer chooses |
| `--headless` | run with no window and no renderer |
| `--frames <count>` | exit after that many frames |

They are read before the gems load, so `--dirs` chooses the gem folder. A
program can set the same things in `on_init` (`app.headless`, `app.frame_cap`,
`app.render_backend`, `app.frame_limit`).

CI runs the same build on Linux, macOS and Windows for every push, then runs
`magic-qa --headless --frames 600` on each. Both must pass before a change
merges to `main`.

Build flags (`-D NAME`): `MAGIC_LOG_DEBUG`, `MAGIC_LOG_TRACE` and
`MAGIC_LOG_QUIET` set the log level. `MAGIC_HOT_RELOAD_GEMS` keeps gem
reloading on in release builds; it is always on in debug builds. `MAGIC_GPU_DEBUG`, given to the
`SDL_gpu` gem, turns on the GPU driver's validation layers.

## Project layout

```
src/magic/          the engine core, one folder per module:
  app/              the app, its main loop and the hooks your program implements
  chrono/           time, dates and frames
  cli/              the command line and its options
  events/           events and who listens to them
  gems/             describing, loading, reloading and watching gems
  graphics/         the render Api table
  input/            key, button and axis codes, and input history
  log/              logging
  maths/            shared maths types
  memory/           tagged allocators and the books they keep
  platform/         the window, input, time, files and libraries, and their Api table
  random/           random numbers and unique IDs
gems/               SDL (base, platform, gpu), filelog, template
tests/unit/         unit tests (c3c test magic-tests), in the same folders as src/magic
tests/qa/           the magic-qa app
project.json        build targets
build.sh            builds everything and runs the tests
```

A module is a folder, and each file in it holds one type or one concern:
`gems/loader.c3` is the `Loader`, `gems/watcher.c3` the file watcher. A test
file is named after the file it tests: `tests/unit/gems/watcher_test.c3`.

## Contributing

1. Branch from `main`, and keep each change to one topic. `main` takes changes
   only through a pull request whose CI run passed.
2. Run `./build.sh`. It must build without warnings and every test must pass.
3. New behaviour comes with unit tests in `tests/unit`:
   - one behaviour per test, written as arrange / act / assert;
   - only through the public API: never make something public just to test it;
   - no files, windows, libraries or network: `tests/unit/support.c3` has a
     `Machine`, a made-up platform, renderer and gem folder for one test;
   - nothing shared between tests, so they can run side by side: no
     module-level variables;
   - no tests of defaults, and nothing changed in the engine to suit a test;
   - a test must fail if the behaviour breaks. A test that cannot fail
     doesn't belong.
4. Code style:
   - State lives in structs with methods, and there are no module-level
     variables: what a function uses is handed to it. Module-level functions
     are for pure helpers.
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
   `on_unload` unregisters. What a gem keeps between calls goes in the state
   slot its hooks are handed (`*state`), allocated from `owner.memory`: it is
   kept across a hot reload, so the new library carries on with it.
