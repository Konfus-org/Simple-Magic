# Magic

Magic is a small game engine. You make a game from **gems**: plugins that the engine loads while the game runs.

Magic is written in [C3](https://c3-lang.org). Its platform gem and its texture gem use [SDL 3](https://libsdl.org),
its renderer uses [Filament](https://google.github.io/filament), its ECS gem uses [flecs](https://www.flecs.dev),
and its model gem uses [Assimp](https://www.assimp.org).

## What

- **The core is small.** It has the app, the main loop, the log, the events, the commands, the memory books, the
  assets, the world and the gem loader.
- **Each other part is a gem.** The window, the input, the renderer, the entities and the
  streaming of the world are gems.
- **A gem is a dynamic library.** It tells the engine its name, the gems that it needs and the functions that it
  supplies.
- **Your program gives the engine a set of hooks.** The engine calls them when the app starts, on each frame and on
  each event.

## Why

- **Speed.** Magic has no virtual machine and no garbage collector. A frame does only the work that you give it.
- **Memory that you can see.** Each allocation goes through an allocator with a tag. You can see what each part
  uses. The app checks that all memory is free when a gem unloads and when the app exits.
- **Parts that you can replace.** You can change a gem and not change the engine. If you do not want SDL, write a
  different platform gem.
- **A short loop.** Change a gem and build it. The app that runs loads the new gem in less than a second, and the
  gem keeps its state.
- **Plain code.** The code is structs and functions. No state is global, so two apps in one process share nothing.

## How

- **The app owns all the state.** A function that writes to the log, allocates or reads a file gets the thing that
  it uses as a parameter.
- **An Api is a table of functions,** such as the window or the renderer. A gem replaces the functions that it
  implements. The other functions keep their defaults, so the engine also runs with no gems.
- **Each frame,** the app reads the clock, gets the events of the gems and updates the input. Then it calls your hooks,
  sends the events and draws. The renderer waits for the GPU, so each turn of the loop is one frame on the screen. Last,
  the app looks for files that changed, and calls the functions that watch them. Gems and assets reload this way.
- **A hot reload** swaps one gem while the app runs. The state of the gem stays.
- **An asset** loads again when its file changes, and each thing that uses it gets the new one. A file that is broken
  gives an error in the log, and the old asset stays. A changed domain makes its entities again, so a change that the
  game made to them is lost. An asset whose file is deleted goes, and is there again when the file comes back. The app
  fires an `events::AssetChange` for each of these.
- **A warm reload** is for a gem that holds a thing outside the engine, such as a window. The engine closes the app
  and opens it again in the same process. A gem whose state has a new size also gets a warm reload, and its state
  starts again.

To write a program, start from the sample in `samples/cubes`. To write a gem, copy `src/gems/template`.

## Run it

```sh
./build.sh
```

The build gets the compiler and the libraries, builds the engine, its gems and its samples, and runs the tests. Its last
line has the commands that start `cubes`, a small town to walk through, `cabin`, a cabin in the mountains, and
`magic-qa`, the QA app. The cabin needs [Git LFS](CONTRIBUTING.md).

- To see the options of the command line, run `magic-qa --help`. A gem adds an option when it registers a command.
- To see a hot reload, change a gem and build it while the QA app runs: `./build.sh template`.
- To see an asset change, edit a file in `samples/cubes/Assets` while `cubes` runs.

[Contributing](CONTRIBUTING.md) has the requirements of the build, its options and its output.

## Contribute

[Contributing](CONTRIBUTING.md) has the steps of a change and the rules of a pull request. Agents follow
[AGENTS.md](AGENTS.md).

## License

Magic has the [MIT License](LICENSE). The SDL gems link to SDL 3, which has the zlib License. The flecs gem
links to flecs, which has the MIT License. The assimp gem links to Assimp, which has the BSD
3-Clause License. The meshopt gem links to meshoptimizer, which has the MIT License. The filament gem links to
Filament, which has the Apache License 2.0.
