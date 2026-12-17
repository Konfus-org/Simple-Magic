# AGENTS.md — Magic engine

Magic is a personal game engine in **C11**; Wizard (the viewport-first editor)
is not in this tree yet. Plugins are called **gems**. Planned, not yet in:
Flecs (ECS), Box3D (physics), Wizard, `apps/`.

## Build, test, run (Windows, MSVC presets)
Run from a Developer Command Prompt / Developer PowerShell so `cl` is on PATH.
- Configure: `cmake --preset msvc-debug`
- Build:     `cmake --build --preset msvc-debug`
- Test:      `ctest --preset msvc-debug`
- Output:    `build/msvc-debug/bin/<platform>/` (exes + `magic.dll` + gems)
- Linux/clang: same commands with `clang-debug` (clang-tidy runs on clang
  presets; msvc presets turn it off).
- `msvc-debug` / `clang-debug` turn on `MG_DEBUG_ENABLED` and
  `MG_HOT_RELOAD_GEMS`. Use `*-optimized` only when a slice is about perf.

A slice is not done if the build has warnings: `MG_WERROR` is ON and
`.clang-tidy` has `WarningsAsErrors: '*'`.

## Repo layout
- `core/include/magic/` — public engine API (`mg_` prefix, C11, exported via
  `export.h`). Adding or changing anything here is a **public API change**.
- `core/src/` — engine implementation; `core/src/pch.h` is the PCH
  (`MG_PCH`). Don't rely on the PCH for includes; include what you use.
- `core/main/main.c` — the `Magic::main` stub that drives the `mg_on_*` app
  callbacks (see `magic/app.h`).
- `gems/` — plugins (SDL, spdlog). Start new gems from `gems/template/`.
- `tests/unit/` — GoogleTest, C++ (`*_test.cpp`). `tests/qa/` — QA harness.
- `cmake/` — `MagicPlatform`, `MagicCompiler`, `MagicTargets` (`mg_add_app`).

## Code conventions
- C11, no compiler extensions; `-Wundef` is an error, so every `MG_*` gate is
  passed explicitly — never rely on a header's `#ifndef` fallback.
- Follow `.clang-format` and `.clang-tidy`; don't hand-format against them.
- Keep each file's existing line endings (the tree mixes CRLF and LF).
- New build option → `option(MG_...)` in the root CMakeLists with the same
  name the headers read.

## How we work: one slice at a time
`PLAN.md` is the source of truth. Read it at the start of every session.

1. **Only work on a slice listed in PLAN.md.** If asked for something not
   listed, propose adding it as a slice first.
2. **Plan before editing** (`/slice`, ideally in plan mode): files to touch,
   approach, the done-check, open questions. Wait for my approval.
3. **Build the slice, nothing more.** Respect the brief's "Out of scope" list.
4. **Run the done-check yourself**, plus build + `ctest`, before reporting.
5. **Stop at the checkpoint** (`/checkpoint`): report, append to PLAN.md,
   propose the next slice, and wait. Never start the next slice on your own.

## Slice size limits — push back if a request breaks these
- Reviewable in ~15 minutes; diff under ~300 changed lines.
- One subsystem (one `core/src/<area>` or one gem), or one seam between two.
- One runnable "done" check: a command, a click path, or a named test.
- If a request needs "and" more than once, or a design doc first, say so and
  propose a split. Tell me plainly when I'm scoping too big.

## Stop and ask me before you
- Touch files outside the slice's scope
- Add or change anything in `core/include/magic/` (public API)
- Add a dependency, a gem, a build option, or a data/file format
- Add a new abstraction (registry, slot table, generic container, etc.)
- Let the diff grow past ~300 lines
- Retry the same failing fix a third time
- Exceed the slice's time-box

## Code modes (the brief states which)
- **spike** — answers one question. Hard-coding, globals, copy-paste OK. Lives
  in a `spike-<topic>` worktree/branch. Never merged. Write the answer in
  PLAN.md.
- **prototype** (default) — works end to end on the happy path. Hard-coded
  values OK behind one function; mark with `// PROTO`. No generic systems, no
  "future-proofing", no abstraction before the third concrete use. Comments:
  one line of *why* where it isn't obvious; long rationale waits for promotion.
- **production** — only for code a second feature already depends on. Unit
  test in `tests/unit/`, error handling, clear API, full rationale comments.

Push back when I polish too early: if I ask for refactors, renames,
generalization, or comment rewrites on spike/prototype code that nothing else
depends on yet, remind me of the mode and suggest logging it under `Cleanup`
in PLAN.md. Never refactor "while you're in there" — cleanup is its own slice.

## Kickoff and decisions
- **Interview first, but only when needed:** if PLAN.md has no North Star, or
  we're starting a new bucket, interview me (one question at a time) to find
  the actual goal and the core decision the work should drive. Then propose
  small buckets, and slice only the current one. Use `/kickoff`.
- **Verify hard-to-reverse decisions explicitly:** public API, file/data
  formats, new dependencies or gems, architecture (e.g. Flecs vs. the
  in-house `core/src/ecs/`). State the decision and the alternative, get a
  yes, and log it in PLAN.md under Decisions with a one-line reason.
- **Guard against drift:** before each slice, check it against the North Star
  and Decisions. If it doesn't serve them, say so.

## Checkpoint report format (always this shape)
- **Changed:** ≤3 bullets + diff size
- **Verify:** exact command or click path
- **Decisions / hacks:** anything stubbed, hard-coded, or decided
- **Open questions**
- **Next slice:** one-line proposal

## Git
- `main` stays green. One branch per bucket, one commit per slice:
  `slice: <verb + result>`.
- Spikes go in a `spike-<topic>` worktree/branch and are not merged.

## Project conventions
<!-- Add only things an agent got wrong twice. Keep this file < 200 lines. -->
