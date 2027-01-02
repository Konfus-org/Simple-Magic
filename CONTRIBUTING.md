# Contributing

## Build

You need `bash`, `curl`, `git`, `cmake` and a C++ compiler. On Windows, use Git Bash, and get the compiler with the
C++ tools of Visual Studio.

The flecs, assimp and lod gems build their libraries from source. On Linux and macOS, SDL also has no
prebuilt library. On Linux, the build of SDL also needs the development packages of X11, which the
[SDL docs](https://wiki.libsdl.org/SDL3/README-linux) list. For a build with no window, set
`SDL3_CMAKE_ARGS="-DSDL_UNIX_CONSOLE_BUILD=ON -DSDL_X11=OFF -DSDL_WAYLAND=OFF"`, as CI does.

The sample `cabin` keeps its large files in Git LFS. Without them it builds, but its assets do not bake, it
does not show its models, and a full release build fails.

The filament gem uses the prebuilt libraries of Filament:

- They are only for Windows x64, Linux x64 and macOS arm64. On a different machine, use `--no-filament`.
- The package for Windows is a download of 850 MB, and takes 4.8 GB in `deps/`. The others take less than 0.4 GB.
- On Linux, the gem needs `clang`, `libc++-dev` and `libc++abi-dev`. It draws on X11 and not on Wayland, so set
  `SDL_VIDEO_DRIVER=x11` when you run the app on Wayland.
- They have no Direct3D. `--render-backend` takes `opengl`, `vulkan` and `metal`.

```sh
./build.sh                                 # get what is missing, build everything and run the tests
./build.sh --optimized                     # or --release; --debug is the default
./build.sh --no-sdl                        # skip the SDL gems
./build.sh --no-filament                   # skip the renderer
./build.sh template                        # rebuild just that gem
./build.sh cubes                           # rebuild just that sample
```

`build.sh` checks the layout of the text and the ban on `std::io`, builds the QA app,
runs the unit tests, and builds each sample and each gem.
It must show no warning and no failed test.

### Baked assets

Some assets need work before the app can use them, such as a shader, which must compile, or a model, which gets its
levels of detail. The baker makes normal asset files with normal `.meta` files from what a person made, and the app loads
those files.

- `src/core/assets/baker.c3` says how a type bakes. A type bakes only if something registered a baker for it. A baker
  can also add more assets, as the gem `lod` does for the levels.
- `src/core/assets/trait.c3` says how a meta file has data for a gem.
- `src/core/assets/shader.c3` says what a shader has in it.
- `src/core/assets/bytes.c3` has the format of a baked file. What a person writes is JSON, which is easy to read, change
  and compare. What the baker writes is bytes, which load faster. A shader keeps its own format.

To give a model levels, add the trait `Lod` to its `.meta` file. With `"Lod": {}`, the gem chooses the distances.
[trait.c3](src/gems/lod/choice/trait.c3) says how to choose them yourself.

This is when the files bake:

- A debug or optimized sample reads the files in `samples/<name>/Assets`. Save a file while the sample runs, and it
  loads again. The app bakes a changed shader itself and stops for about a second. If the file has a mistake, the log says
  where, and the app keeps the last asset that was right.
- `build.sh` runs each sample with the option `--bake`, so a mistake in an asset that bakes also fails the build.
- The baked files are in `deps/baked/`. A file bakes again only after a change of the file, of a file that it includes,
  or of what bakes it: the `source_version` of a gem that loads or bakes the type, or the `version` that a program gives
  its serializer or its baker. Its `.meta` file also counts, because a baker can read a trait.
- A release cannot bake, and has no `--bake`. Its serializers read a baked file as they read each other asset. So
  `build.sh --release` first does an optimized build, which then bakes a copy of the assets for the release.
- With `--no-filament`, the build bakes nothing, so such a release shows no model.
- For a program of your own, set `baked_folder` in the `dirs` of its `app::Config`. For its release, copy the assets and
  run `./game --bake <the copy>`.

### The build output

The build writes two folders. `<platform>` is the system, `clang`, the processor and the configuration, such as
`win-clang-x64-debug`, `linux-clang-x64-release` or `macos-clang-arm64-debug`. The name has `clang` because `c3c`
makes its code with LLVM.

| Folder | Holds |
| --- | --- |
| `build/bin/<platform>/` | The QA app, the samples, the `Gems` folder and the libraries that the gems load, such as `SDL3.dll`. A release has no QA app, and has the `Assets` folder. |
| `build/obj/<platform>/` | Each other file: the unit tests, the object files, and the `.pdb` and `.lib` files of Windows. |

- The `build/bin/<platform>/` of a release holds only what a person needs to run the app. Put the folder in a zip.
  If you ran the app in the folder, delete `logs/` first.
- A full release build runs each sample from a copy of the folder, and fails if a log has an error.
- The debug and optimized samples read their assets from `samples/`, so they run only from their folder in `build/bin/`.
- A full build deletes the two folders of its `<platform>` first, so that no file of an older build stays in them.
- A full build also deletes each other file in `build/`. It keeps the folders of the other configurations.
- Do not make the build write a different file into `build/bin/<platform>/`. Put it in `build/obj/<platform>/`.
- The app writes a `logs` folder where it runs. Delete it before you make the zip.

### Configurations

| Configuration | Compiler checks | Speed | On Windows |
| --- | --- | --- | --- |
| `--debug` | On | Not optimized | A console app, with the debug C runtime |
| `--optimized` | On | Optimized | A console app, with the debug C runtime |
| `--release` | Off | Optimized | An app with no console window, with the release C runtime |

- Release only `--release`. The debug C runtime is only on a machine that has Visual Studio.
- A release app on Windows needs `VCRUNTIME140.dll`, which the Visual C++ Redistributable of Microsoft installs.
- A release app has no console, so it shows no log. Read its log in the `logs` folder of the app.
- The log has one file for each day, and the app keeps the last 10 files.
- The compiler checks are the contracts, the bounds checks and the null checks. The reload of gems and assets is on
  with them, or with the `MAGIC_HOT_RELOAD` flag.
- `build.sh` sets the subsystem of Windows at the link step. Do not use `@winmain`: it removes the name of the
  program from the arguments, and the engine then ignores the first option.
- The unit tests always run with the compiler checks on.

### What the build downloads

You do not install `c3c` or a library that a gem links to. The build gets each one and puts it in `deps/`, which Git ignores.

| Thing | Who gets it | Where the version is |
| --- | --- | --- |
| `c3c` | `tools/c3c.sh` | `C3C_VERSION` in `tools/c3c.sh` |
| The libraries of a gem, such as SDL 3 and Filament | The `deps.sh` in the folder of the gem | That `deps.sh` |

`deps/baked/` also has the baked assets, which the build makes itself.

- A gem gets its own libraries, so that a project that removes the gem also removes its downloads.
- The `deps.sh` of a gem also copies the library that the app loads into `build/bin/<platform>/`.
- A script gets a thing again only when its version changes. To get all again, delete `deps/`.
- To use a `c3c` that is installed, set `C3C=/path/to/c3c`. Older 0.8 compilers do not build Magic.
- To use an SDL 3 that is installed, set `SDL3_LIB_DIR=/path/to/sdl3/lib`. The build then copies no SDL library
  into `build/bin/<platform>/`, so do not release that folder.
- To give the build of SDL more `cmake` arguments on Linux and macOS, set `SDL3_CMAKE_ARGS`.

### Run the QA app

```sh
cd build/bin/win-clang-x64-debug && ./magic-qa --headless --frames 600
```

To see the options of the command line, run `./magic-qa --help`.

### Build flags

Give a flag to `c3c` as `-D NAME`.

| Flag | Effect |
| --- | --- |
| `MAGIC_LOG_DEBUG`, `MAGIC_LOG_VERBOSE`, `MAGIC_LOG_TRACE`, `MAGIC_LOG_QUIET` | Sets the level of the log. |
| `MAGIC_HOT_RELOAD` | Keeps the reload of gems and assets on in a release build, which still cannot bake. The other builds always have it on. |

## Make a change

1. Read the [README](README.md) to learn what Magic is and how it works.
2. Once for each clone, turn the git hooks on: `git config core.hooksPath .githooks`.
3. Make a work branch from `dev`. Name it `<type>/<feature>`, such as `fix/aligned-block-release`. If the work has more
   than one topic, make a branch from the work branch for each topic ([CI](docs/CI.md#branches)).
4. Before you change an area, read its doc in `docs/`.
5. Make the change. Keep it to one topic.
6. Give new behaviour a unit test. For a fix, write the test first and see it fail.
7. If the change alters how an area works, update its doc in the same change.
8. Run `./build.sh`, then the QA app.
9. Open a pull request from your fork into `dev`.

Code follows the [Code Standards](docs/CODE_STANDARDS.md). Tests follow [Tests](docs/TESTS.md). Docs follow the
rules of the [ste-docs skill](.claude/skills/ste-docs/SKILL.md).

## Pull requests

- Keep a branch short.
- A maintainer reviews the pull request. The maintainer approves it when each comment has an answer.
- The reviewer checks that the change follows the Code Standards and
  [Simplest First](.claude/skills/cleanup/SKILL.md#simplest-first).
- The Linux, macOS and Windows jobs of [CI](docs/CI.md) must pass before the merge.
- A release is a pull request from `dev` into `main`. The rules of that merge are in [CI](docs/CI.md).

## AI-assisted work

AI-assisted contributions follow the same standards. You must understand what you submit, explain it and be ready to
change it. A person reviews and approves each change before it merges. Agents follow [AGENTS.md](AGENTS.md).
