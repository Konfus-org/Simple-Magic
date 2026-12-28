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
 ┌───────── Application ──────────┐
 │ log · events · command line    │    your program (app::Hooks)
 │ platform · renderer · input    │◀── on_start, on_update, on_event, ...
 │ gem loader ── file watcher     │
 └───────┬────────────────────────┘
         │ loads, reloads, unloads
   ┌─────┴─────┬────────────┬──────────┐
 SDL_base  SDL_platform  SDL_gpu    filelog  ...
```

- **The Application** owns everything: the memory books, the log, the event registry,
  the command line, the platform, the renderer, the input history and the gem
  loader. Your program implements the hooks it needs, and the app calls them
  each frame.
- **Nothing is global.** There is no engine state outside an app: whatever
  logs, allocates or reads a file is handed what it does it with
  (`app.log`, `app.memory`, `app.files`). Two apps in one process share
  nothing.
- **Gems** implement **Apis**: the window, the input, the clock, the files, the libraries and the
  renderer are tables of function pointers, and a gem supplies the ones it implements. The rest keep their
  defaults. Time, files and library loading default to the standard library,
  so the engine runs with no gems at all. Each function is handed the
  `Window`, `Files` or `Renderer` it is called on, where a gem keeps its own state.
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

fn void Game.on_update(&self, Application* app, Millis dt) @dynamic
{
    if (app.input.is_key_pressed(SPACE)) self.jumps++;
}

fn int main(String[] args)
{
    Game game;
    Application app;
    return app.run(args, &game);
}
```

A gem:

```c3
module my_gem;
import magic;

fn void on_load(Application* owner, void** state) => owner.log.info("Hello from my gem!");

fn uint describe(void* desc, uint abi) @export("mg_gem_describe")
{
    return gems::describe(desc, abi, "my_gem", "1.0", "Says hello", "Me", hooks: { .on_load = &on_load });
}
```

`src/gems/template` is a fuller starting point.

## Running it

You need `bash`, `curl` and `git`, and `cmake` with a C compiler on Linux and macOS. `build.sh` gets the rest and
puts it in `deps/`: [c3c 0.8.7](https://github.com/c3lang/c3c/releases/tag/v0.8.7), and SDL 3 for the SDL gems.

```sh
./build.sh                                 # get what is missing, build everything and run the tests
./build.sh --no-sdl                        # skip the SDL gems
./build.sh template                        # rebuild just that gem
SDL3_LIB_DIR=/path/to/sdl3/lib ./build.sh  # use an SDL 3 that is installed
C3C=/path/to/c3c ./build.sh                # use a c3c that is installed

export PATH="$PWD/deps/SDL3/lib:$PATH"     # LD_LIBRARY_PATH on Linux, DYLD_LIBRARY_PATH on macOS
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
src/core/           the engine core, one folder per module:
  app/              the app, its main loop and the hooks your program implements
  chrono/           time, dates and frames
  cli/              the commands of the command line and the frame rate report
  debug/            the log
  events/           events and who listens to them
  gems/             describing, loading, reloading and watching gems
  graphics/         the render Api table
  maths/            shared maths types
  memory/           tagged allocators and the books they keep
  platform/         the window, the input, the clock, the files and the libraries, each with its Api table
  random/           random numbers and unique IDs
src/gems/           SDL (base, platform, gpu), filelog, template
tests/unit/         unit tests (c3c test magic-tests), in the same folders as src/core
tests/qa/           the magic-qa app
project.json        build targets
build.sh            gets c3c, builds everything and runs the tests
deps/               what the build downloads; Git ignores it
```

A module is a folder, and each file in it holds one type or one concern:
`gems/loader.c3` is the `Loader`, `gems/watcher.c3` the file watcher. A test
file is named after the file it tests: `tests/unit/gems/watcher_test.c3`.

## Contributing

1. Branch from `dev`, and keep each change to one topic. Name the branch `<type>/<feature>`.
2. Follow the [Code Standards](docs/CODE_STANDARDS.md) and [Tests](docs/TESTS.md).
3. Run `./build.sh`. It must show no warning and no failed test.
4. Open a pull request into `dev`. [CI](docs/CI.md) must pass before the merge.
5. A release is a pull request from `dev` into `main`.

Agents follow [AGENTS.md](AGENTS.md).

## License

Magic has the [MIT License](LICENSE). The SDL gems link to SDL 3, which has the zlib License.
