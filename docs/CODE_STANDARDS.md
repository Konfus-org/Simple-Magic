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
- A function that acts on a type of ours is a method of that type, such as `gem.bind()`. A function that an `Api` table
  or a hook needs is not, because its signature is fixed.
- The compiler cannot hide a method of a public type. Put an internal one after `module <name> @private;`, and do not
  call it from a different module.
- Each public function has a unit test ([Tests](TESTS.md)).
- A type that only one gem uses stays in that gem.
- In a gem, only the entry point is public.

## Gems

- A new gem starts as a copy of `src/gems/template`. Add its target to `project.json` and its name to `build.sh`.
- A gem gets its own third-party libraries. Its folder has a `deps.sh` that puts them in `deps/` and prints the
  `c3c` arguments that link to them, as `src/gems/SDL/deps.sh` does. Do not get a library of a gem in `build.sh`.
  It also copies the library that the app loads into the folder that `build.sh` gives it.
  `build.sh` finds the script by the name of the target: `src/gems/<target>/deps.sh`, or `src/gems/<folder>/deps.sh`
  for a target with the name `<folder>_<part>`.
- A gem has no module-level variable. It keeps its state in the state slot, `gem.state`.
  The one exception is the allocator of `src/gems/SDL/base`, because the memory functions of SDL get no context.
- Allocate from `gem.memory`, not from `gem.owner.memory`. A gem that unloads and did not free all of it stops the app.
- Describe the type of the state with `gems::@state`. The engine allocates the state, keeps it across a hot reload and
  frees it. If the state holds more memory, give the type a method `free`.
- The state must not hold what closes with the library of the gem: a function, a constant text, an `any`, a `typeid` or
  an allocator that the gem makes. Use the allocators of `gem.memory`. If that is not possible, use `reload: WARM`.
- Register a listener, a logger or a command with the `Gem`, such as `gem.register_command`. The engine then removes it
  when the gem unloads. It does not know of a registration with `gem.owner.events`, `gem.owner.log` or
  `gem.owner.commands`, and a call to a function of a closed library is a crash.
- `on_unload` gives back each thing that `on_load` took, but not what the state keeps. Both run in each hot reload.
- An `Api` function gets the type of its table, such as the `Window` or the `Renderer`, as its first parameter.
- If you change `Desc`, `Hooks` or an `Api` table, increase `ABI_VERSION`. Do the same if you change the fields of
  `Application` or of a struct in it, because a gem reads them at their place in memory.

## Failures and null

- Handle an optional or a fault where it comes back. Do not use `!!`.
- Each pointer parameter has a contract: `@param [&in]`, `[&out]` or `[&inout]`. The `&` means that it is not null.
- A pointer that can be null gets no `&`. The code handles the null.
- Do not guard against a case that cannot occur.
- A log line says what occurred and to what, one time. A line that repeats each frame is `debug` or `trace`.
- Clean up with `defer`, next to the thing that needs the cleanup.

## Memory

- Allocate through `app.memory.allocator(<tag>)`, or `gem.memory.allocator(<tag>)` in a gem.
  Do not use the `UNKNOWN` tag.
- Temporary memory in an `@pool` block is permitted, such as `tmem` and `string::tformat`. The block releases it.
- Free each block with the allocator that gave it. The ledger must balance when the app closes.

## Cross platform

All code runs on Linux, macOS and Windows.

- Use the disk, the clock and dynamic libraries only through `Files`, `Clock` and `Libraries`.
- Do not use `std::io`, `std::os`, `std::time` or `libc` outside `src/core/platform`. A platform gem cannot replace
  what goes around our modules. `build.sh` checks this rule.
- Do not print. Write to the log of the app, such as `app.log.info`, so that each logger gets the line.
  Only a logger calls `platform::write_console`.
- Do not write an OS name, a path separator or a library extension outside the platform module.
  Use `platform::LIBRARY_EXT` for the extension.
- Code that only one OS needs goes behind `env::LINUX`, `env::DARWIN` or `env::WIN32`.

## Names

- A name does not repeat its module: `events::Registry`, not `EventRegistry`.
- Write the module each time you use a type of `src/core`: `gems::Loader`, not `Loader`. The name alone does not
  say what the type is. This rule also applies in the module of the type. Only the declaration of the type and of
  its methods has no module. A type that a gem, a test or the QA app keeps for itself needs no module.
- Put the action first and the subject second: `read_dir`, `find_symbol`.
- Use the words that the code already uses. One word means one thing in all the code.
- Do not use `Manager`, `Helper`, `Handler`, `Util`, `Info` or `Impl` in a name. The one exception is
  the module `utils`, for code that belongs to no other module.
- A function that can fail, so one that returns an optional such as `void?`, has `try` before its action: `try_load`,
  `std_try_read_file`. The caller then sees that it must handle a fault. The one exception is a function whose name an
  interface of the standard library gives, such as `acquire`.
- A function that answers a question returns a bool, and its name starts with `is`, `has`, `can` or `was`.
  A function that does work can return a bool that says if the work was done, such as `copy_file`.
- A number that is a time has its unit in its type or its name, such as `Millis`.
- A file has the name of its main type. A test file has the name of the file that it tests, and `_test`.
- A file of bindings, such as `src/gems/SDL/sdl3.c3`, keeps the names of the library that it binds.

## Layout

`build.sh` checks the rules of "Text" and stops at the first file that breaks one.

### Folders

| Folder | Holds |
| --- | --- |
| `src/core/<module>/` | One module of the engine. The folder has the name of the module. |
| `src/gems/<name>/` | One gem. |
| `tests/unit/<module>/` | The unit tests of one module, in the same folders as `src/core`. |
| `tests/qa/` | The QA app. |
| `docs/` | The standards. |

- A file holds one type or one concern, and has its name in `snake_case`.
- A new type goes in the folder of its module. Do not add a folder for one file.

### The order in a file

1. A doc comment that says what the file is for.
2. The `module` line.
3. The `import` line.
4. Constants, aliases and faults.
5. Types.
6. Public functions and methods. The methods of a type stay together.
7. `module <name> @private;`, then the private functions and the internal methods.

A file of bindings, such as `src/gems/SDL/sdl3.c3`, follows the order of the library that it binds.

### Text

- Indent with 4 spaces. Do not use a tab.
- A line has 120 characters or fewer.
- A line ends with a Unix line ending (LF). `.gitattributes` makes git commit and check out LF.
- A file ends with one line ending. A line has no space at its end.
- One blank line separates two declarations. Do not write two blank lines together.
- `.editorconfig` sets these rules for an editor, and `.c3fmt` sets them for the formatter of `c3ls`.
- To keep a block as it is, put it between `// c3fmt off` and `// c3fmt on`. Use this only when the layout has a
  meaning.

### Case

| Thing | Case | Example |
| --- | --- | --- |
| Module, function, variable, field, file | `snake_case` | `read_dir` |
| Type, alias of a type | `PascalCase` | `TaggedAllocator` |
| Constant, enum value, fault | `UPPER_SNAKE_CASE` | `ABI_VERSION` |
| Macro that takes a body or an expression | `@snake_case` | `@with_machine` |

### Braces and long lines

- A brace goes on a line of its own. An initializer is the exception: `Api api = {`.
- A short `if` with one statement stays on one line. If it is too long, give it braces.
- A function of one expression uses `=>`. If the line is too long, put its parameters on lines of their own, and
  write `) =>` before the expression.
- When a call is too long, put its arguments on lines of their own, 4 spaces in. The `)` goes on its own line.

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
