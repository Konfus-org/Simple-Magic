# Tests

The unit tests check one unit at a time. They are in `tests/unit`, in the same folders as in `src`, or below
`tests/unit/tools` for a program of `tools`.
The tests of `src/core/ecs` are thus in `tests/unit/core/ecs`. A gem that needs a library of its own has no unit test.

## Run the tests

- To build all and run all the tests, run `./build.sh`.
- To run only the tests, run `deps/c3c/c3c test magic-tests`.

## What a test covers

- **One unit.** A test checks one type or one function. Do not write end-to-end tests.
- **No I/O.** A test does not use the disk, the network, the clock, a window or a real library.
- **Public API only.** Do not make a thing public, or add a thing, only for a test.
- **Each public function.** Each public function has a test. Public behaviour has tests too, such as a hot reload.
- **Our code only.** Do not test the standard library or third-party code.
- **No shared state.** A test file has no module-level variable. A test does not depend on a different test.
- **No start values.** Do not test a default. Test the behaviour that changes the state.

## How to write a test

- **One behaviour.** If the name of a test needs "and", write two tests.
- **Arrange, act, assert.** Write the three parts in that order, with a blank line between them.
- **A sentence as the name:** `close_writes_the_leak_report_to_the_log_file`.
- **Fails first.** A test must fail when the behaviour breaks. Break the code one time to make sure.
- **Fakes only at the edge.** Use the `Machine` of `tests/unit/support.c3` for the platform, the renderer and the gems.
- **Real types for the rest.** Do not make a fake of a type of ours only to make a test shorter.

## The QA app

`magic-qa` runs the engine with each gem in the `Gems` folder of the build output ([Contributing](../CONTRIBUTING.md#the-build-output)). It checks on exit that the loop ran and the memory balanced.

- To run it with a window, run `cd build/bin/<platform> && ./magic-qa`.
- To run it with no window, run `cd build/bin/<platform> && ./magic-qa --headless --frames 600`.
