# Project facts for the skills

The skills in `.claude/skills/` are the same for each project. They read here what is different in Magic.
To use a skill in a different project, copy it and write a `PROJECT.md` there.

## Commands

Run each command in the root of the repository. `<platform>` is the folder that the build made
([The build output](CONTRIBUTING.md#the-build-output)).

| Name | Command | Time limit |
| --- | --- | --- |
| Build | `./build.sh` | 10 minutes |
| Tests | `deps/c3c/c3c test magic-tests` | 3 minutes |
| Run | `cd build/bin/<platform> && ./magic-qa --headless --frames 600` | 1 minute |

- The build also runs the tests. It must show no warning and no failed test.
- A release has no QA app.
- The QA app, `magic-qa`, does not stop on its own without `--frames`.

## Branches

- The base branch is `dev`. A work branch starts from it and merges into it ([Branches](docs/CI.md#branches)).
- CI must pass on Linux, macOS and Windows before the merge.

## Documents

| Name | Document |
| --- | --- |
| Standards | [Code Standards](docs/CODE_STANDARDS.md) |
| Names | [Names](docs/CODE_STANDARDS.md#names) |
| Tests | [Tests](docs/TESTS.md) |
| CI | [CI](docs/CI.md) |

## Bugs to look for

- Memory of a gem that neither `on_unload` nor the `free` of its state gives back.
- A listener, a log sink or a command that a gem does not register with its `Gem`.
- A block that goes back to a different allocator than the one that gave it.
- A module-level variable, and a thing that a function uses but does not get as a parameter.
- Work that runs each frame and allocates.
