# Code Standards

These rules are for each `.c3` file in the engine, the gems and the tests.

## How we write code

Write the engine as data that flows through functions.

- **Top to bottom.** A reader starts at `main` and follows direct calls down. Do not chain events into more events.
- **Nothing is global.** Do not write a module-level variable. Pass in each thing that a function uses.
- **State is in structs.** The app owns its memory, its log, its platform and its renderer.
- **Direct calls.** Call a function by its name. Use a function pointer only for a hook or an `Api` entry.
- **Shallow.** Keep functions flat, folders flat and call chains short.
- **One function for one job.** When two places do the same thing, one function does it.
- **Delete dead code.** Do not keep it in a comment.

[Simplest First](../.claude/skills/cleanup/SKILL.md#simplest-first) has the rules that keep a change small.

## Visibility

- Public is for what a game, a gem or an editor uses. Each other thing is private.
- The compiler gives a method the visibility of its type. Write internal code as a `@private` function, not as a method.
- Each public function has a unit test ([Tests](TESTS.md)).
- A type that only one gem uses stays in that gem.

## Gems

- A new gem starts as a copy of `gems/template`. Add its target to `project.json` and its name to `build.sh`.
- A gem has no module-level variable. It keeps its state in the state slot that its hooks get.
- Allocate the state from `owner.memory`. The slot stays across a hot reload.
- `on_unload` removes each thing that `on_load` registered.
- An `Api` function gets the `Platform` or the `Renderer` as its first parameter.
- If you change `Desc`, `Hooks` or an `Api` table, increase `ABI_VERSION`.

## Failures and null

- Handle an optional or a fault where it comes back. Do not use `!!`.
- Each pointer parameter has a contract: `@param [&in]`, `[&out]` or `[&inout]`. The `&` means that it is not null.
- A pointer that can be null gets no `&`. The code handles the null.
- Do not guard against a case that cannot occur.
- A log line says what occurred and to what, one time. A line that repeats each frame is `debug` or `trace`.
- Clean up with `defer`, next to the thing that needs the cleanup.

## Memory

- Allocate through `app.memory.allocator(<tag>)`. Do not use the `UNKNOWN` tag.
- Free each block with the allocator that gave it. The ledger must balance when the app closes.

## Cross platform

All code runs on Linux, macOS and Windows.

- Use the disk, the clock and dynamic libraries only through `Platform`.
- Do not write an OS name, a path separator or a library extension outside the platform module.
- Code that only one OS needs goes behind `env::LINUX`, `env::DARWIN` or `env::WIN32`.

## Names

- A name does not repeat its module: `events::Registry`, not `EventRegistry`.
- Put the action first and the subject second: `read_dir`, `open_library`.
- Use the words that the code already uses. One word means one thing in all the code.
- Do not use `Manager`, `Helper`, `Handler`, `Util`, `Info` or `Impl` in a name.
- `is`, `has`, `can` and `was` start a function that returns a bool.
- A number that is a time has its unit in its type or its name, such as `Millis`.
- A file has the name of its main type. A test file has the name of the file that it tests, and `_test`.

## Layout

- Indent with 4 spaces. Do not use a tab in a file.
- `.editorconfig` sets this for an editor, and `build.sh` refuses a file with a tab.

## Functions

- A function reads from top to bottom: guard clauses, setup, the main path, the result.
- Do not nest three levels deep. Use a guard clause or an early `continue`.
- A function can be long when it is one flow. Split it only when a second caller needs a step.
- Do not add a `bool` parameter that makes a function do a different job. Write two functions.

## Comments

- A doc comment (`<* *>`) is one sentence that says what the thing is for.
- A `//` comment says why. Do not say what the code does.
- When you change code, change or delete each comment beside it that is no longer true.
- Code or a value from a different work names its source (the cite-sources skill).
