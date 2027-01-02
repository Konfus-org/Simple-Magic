# Code Standards

These rules are for each `.c3` file of the engine, the gems and the tests.

## How we write code

Write the engine as data that flows through functions.
[Simplest First](../.claude/skills/cleanup/SKILL.md#simplest-first) has the rules that keep a change small.

- **Top to bottom.** A reader starts at `main` and follows direct calls down. Do not chain events into more events.
- **Nothing is global.** Do not write a module-level variable. Pass in each thing that a function uses.
- **State is in structs.** The app owns its memory, its log, its platform and its renderer.
- **A system keeps what most of its functions need.** A system, such as the asset registry, the world or the renderer,
  takes the log and the other systems in its `init`, and keeps a pointer to each. The calls thus stay short, and `init`
  shows in one place what the system uses. What only one or two functions need is a parameter of those functions, such
  as the window of `Renderer.draw`.
- **Data is only data.** An asset, a component or an event holds no pointer to a system. A function that belongs to no
  system takes what it uses as a parameter.
- **Direct calls.** Use a function pointer only for a hook or an `Api` entry, and an interface only for a thing with
  data of its own that a gem or a program adds, such as a `debug::LogSink`.
- **Shallow.** Keep functions flat, folders flat and call chains short.
- **One function for one job.** Two places that do the same thing call one function.
- **No dead code.** Delete it. Do not keep it in a comment.

## Visibility

- Make public only what a game, a gem or an editor uses. In a gem, only the entry point is public.
- Write a function that acts on a type of ours as a method, such as `gem.bind()`. A function for an `Api` table or a
  hook is not a method, because its signature is fixed.
- Put an internal method in the private module, and do not call it from a different module. The compiler does not
  stop you.
- Give each public function a unit test ([Tests](TESTS.md)).
- Keep a type that only one gem uses in that gem.

## Gems

### Make a gem

- Start from a copy of `src/gems/template`. Add the target to `project.json` and the name to `build.sh`.
- Get a third-party library in the `deps.sh` of the gem, not in `build.sh`. Use `src/gems/SDL/deps.sh` as the model. It:
  - puts the library in `deps/`
  - copies what the app loads into the folder that `build.sh` gives it
  - prints the `c3c` arguments that link to the library.
- Put the script in `src/gems/<target>/`. For a target `<folder>_<part>`, put it in `src/gems/<folder>/`.
- If a library has large structs or no C API, write a small C wrapper that `deps.sh` builds, as `src/gems/flecs` does.
- Give an `Api` function the type of its table as the first parameter, such as the `Window`.
- Recommend a new `ABI_VERSION` when you change `Description`, `Hooks`, an `Api` table, or a field of `Application` or of a
  struct in it. A gem reads them at their place in memory. Only the user decides to change it.

### State and memory of a gem

- Keep the state in `gem.state`, and describe its type with `gems::@state`. The engine allocates it, keeps it across a
  hot reload and frees it. If it holds more memory, give the type a method `free`.
- Do not write a module-level variable. The two exceptions are in `src/gems/SDL/base` and `src/gems/flecs`, because the
  memory functions of SDL and flecs get no context.
- Do not keep in the state what closes with the library: a function, a constant text, an `any`, a `typeid` or an
  allocator that the gem makes. If you must, use `reload: WARM`.
- Do not pass an `Object` or an `any` between a gem and the engine. Each has its own type ids. An interface can pass,
  because its methods come with it.
- Name a type with `type_id(Model)`, which is the same number in each library. Do not compare the names of
  types. A name is only for a file that a person reads, and for the log.
- Allocate from `gem.memory`, not from `gem.app.memory`. If a gem does not free all of it, the app stops.

### Load and unload

- Register a listener, a log sink, a command, an asset serializer, a baker, an asset trait or a component type
  with the `Gem`, such as `gem.register(HELLO)` for a command. Do not use `gem.app` for this. The engine then does not
  know of it, and calls a function of a closed library.
- In `on_unload`, give back each thing that `on_load` took, but not what the state keeps. Both run in each hot reload.
- Join each thread of the gem in `on_unload`, because its function is in the library that closes.

## Failures and null

- Handle a fault on the line that gets it, or pass it on with `!`. Do not use `!!`.
- Clean up with `defer`, immediately after the line that takes the thing. Use `defer catch` for what only a failure
  must undo.
- Give each pointer parameter a contract: `@param [&in]`, `[&out]` or `[&inout]`. If it can be null, leave out the `&`
  and handle the null.
- Say `Owned` or `Not owned` in the comment of each pointer or slice in a struct. The owner frees it.
- Use a generic or a typed macro, not a `void*`. The exception is data for a gem or a C library, because a function
  pointer cannot be generic. Give the caller a typed function around it, such as `World.@each` or `events.register`.
- Do not guard against a case that cannot occur.
- Log what occurred and to what, one time. A line that repeats each frame is `trace`.
- Use `log.debug` only for a temporary line, and delete it before you commit.

## Memory

- Allocate through `app.memory.allocator(<tag>)`, or `gem.memory.allocator(<tag>)` in a gem. Do not use `UNKNOWN`.
- Use `tmem` and `string::tformat` only in an `@pool` block, which releases their memory.
- Free each block with the allocator that gave it. The ledger must balance when the app closes.

## Cross platform

All code runs on Linux, macOS and Windows.

| For | Use | Do not use |
| --- | --- | --- |
| Disk, clock, dynamic libraries, threads | `FileSystem`, `Clock`, `Libraries`, `Threads` | `std::io`, `std::os`, `std::time`, `std::thread`, `libc` |
| Output | The log of the app, such as `app.log.info` | A print. Only a log sink calls `platform::write_console`. |
| Extension of a library | `platform::LIBRARY_EXT` | The text of the extension |
| Code for one OS | `env::LINUX`, `env::DARWIN`, `env::WIN32` | The name of an OS |

Only `src/core/platform` can use the third column and write a path separator, because a platform gem cannot replace what
goes around our modules. `build.sh` checks the first row.

## Names

- Do not repeat the module in a name: `events::Registry`, not `EventRegistry`.
- Write the module before each type of `src/core`, also in its own module: `gems::Loader`, not `Loader`. The exceptions
  are the declaration of the type and of its methods, a type that a gem, a test or the QA app keeps for itself, and a
  type of the root module `magic`.
- Put the action first: `read_dir`, `find_symbol`.
- Use the words that the code already uses. One word means one thing.
- Do not use `Manager`, `Helper`, `Handler`, `Util`, `Info` or `Impl`.
- Put in the root module `magic` only what each module can need, such as `TypeId`. A different thing goes in the module
  that says what it is, such as `maths::Vector3`.
- Write no module before a name of the root module, as with a basic type: `TypeId`, `type_id(Model)`. Give a function, a
  macro or a constant of it the attribute `@builtin`, which lets C3 find it with no module.
- Start a function that can fail with `try`, such as `try_load` or `std_try_read_file`. It returns an optional, such as
  `void?`. The exception is a name that the standard library gives, such as `acquire`.
- Start a function that answers a question with `is`, `has`, `can` or `was`. It returns a bool. A function that does
  work can also return a bool, which says if the work was done.
- Put the unit of a time in its type or its name, such as `Millis`.
- Name a file for its main type, and a test file for the file that it tests: `loader.c3`, `loader_test.c3`.

### Case

| Thing | Case | Example |
| --- | --- | --- |
| Module, function, variable, field, file | `snake_case` | `read_dir` |
| Type, alias of a type | `PascalCase` | `TaggedAllocator` |
| Constant, enum value, fault | `UPPER_SNAKE_CASE` | `ABI_VERSION` |
| Macro that takes a body, an expression or a type | `@snake_case` | `@with_machine` |
| Macro that a caller uses as a function | `snake_case` | `log.info` |

## Layout

### Folders

| Folder | Holds |
| --- | --- |
| `src/core/<module>/` | One module of the engine |
| `src/core/resources/` | The shaders of the default look and of the placeholders, which each renderer gem compiles |
| `src/gems/<name>/` | One gem |
| `tools/` | The scripts and programs of the build |
| `samples/<name>/` | One program that shows how to use Magic, with its assets in `Assets` |
| `tests/unit/core/<module>/` | The unit tests of one module of the engine |
| `tests/unit/gems/<gem>/` | The unit tests of one gem |
| `tests/qa/` | The QA app |
| `docs/` | The standards |

- Put one type or one concern in a file.
- Put a new type in the folder of its module. Do not add a folder for one file.

### The order in a file

Write the sections in this order. Leave out an empty one. Each banner has the form `// --- Types ---`, with a blank line
after it.

| Banner | Holds, in this order |
| --- | --- |
| (none) | A doc comment that says what the file is for, `module`, `import` |
| `Constants and faults` | `const`, faults |
| `Types` | `enum`, `struct` and `union`, `alias`. Public types come first. |
| `Public API` | Public functions, from the entry points to the small ones. Then public methods, one type after the other. |
| `Private API` | `module <name> @private;`, then internal methods, private functions and the methods of private types |

- Import the standard library first, then third-party modules, then ours. Sort each group by the alphabet:
  `import std::collections::list, sdl3, magic;`.
- Put a test in a test file, never beside the code that it tests. In a test file, `Public API` holds the `@test`
  functions, and `Private API` holds the helpers with no private module.
- In a file of bindings, such as `src/gems/SDL/sdl3.c3`, keep the names and the order of the library. Use no banners.

### Text

`build.sh` checks the first four rules. `.editorconfig` sets them for your editor. Do not run a formatter on a `.c3`
file: `c3ls` 1.4.20 and `c3fmt` 0.3.6 break these rules.

- Indent with 4 spaces, not with a tab.
- Write 120 characters or fewer on a line, with no space at the end.
- End each line with LF, and each file with one line ending.
- Do not write two blank lines together.
- Put one blank line between two declarations, and between the stages of a function, such as the checks, the work and
  the result.
- Put one space after `if`, `for`, `foreach` and `while`, and around an operator. Put none inside parentheses.
- Put `*` and `[]` against the type: `Window* window`, `char[] data`.

### Braces and long lines

- Put a brace on its own line. The exception is an initializer: `Api api = {`.
- Leave out the braces of an `if`, `for`, `foreach` or `while` only if all of it fits on one line of 80 characters.
- Always use braces for an `if` with an `else`, because C3 needs them.
- Use `=>` for a function of one expression. If the line is too long, put each parameter on its own line, and write
  `) =>` before the expression.
- If a call is too long, put each argument on its own line, 4 spaces in, and the `)` on its own line.

## Structs and variables

- Group the fields that belong together. In a large struct, start a group with a blank line and a `//` comment.
- In a group, put the largest alignment first, for less padding: pointers, slices and 64-bit numbers, then 32-bit
  numbers and enums, then `bool`. A struct of a library keeps its order.
- Declare one variable or field on each line.
- Do not write `= 0`, `= null` or `= {}` in a declaration, because C3 sets each variable to zero. Use `@noinit` only
  where a measurement shows that it helps.
- To clear a struct, write `*self = {};`.

## Functions

- Write a function from top to bottom: guard clauses, setup, the main path, the result.
- Do not nest three levels deep. Use a guard clause or an early `continue`.
- Split a long function only when a second caller needs a step.
- Do not add a `bool` parameter that changes the job of a function. Write two functions.

## Comments

- In a doc comment (`<* *>`), say in one sentence what the thing is for.
- In a `//` comment, say why. Do not say what the code does.
- When you change code, correct or delete each comment that is no longer true.
- Name the source of code or a value from a different work (the cite-sources skill).
