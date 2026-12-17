# PLAN.md

## North Star
<!-- Filled in by /kickoff. Changes only with explicit sign-off. -->
- Goal: TODO — what tiny game/toy (or learning goal) is Magic serving right now?
- Core decision this work drives: TODO
- First thing a player/user does: TODO

## Where the code is today
<!-- Starting snapshot; /kickoff can correct it. -->
- C11 core (`core/`): memory, collections, commands, events, files, time,
  random, gems loading, platform/rendering slots, logging. ECS is headers only.
- Gems: SDL (base, gpu, platform), spdlog, template.
- Tests: GoogleTest unit tests for core collections, memory, files, commands, gems.
- Not started: Wizard, `apps/`, Flecs, Box3D, multiplayer.
- Last commit: "Add component registry headers and file logging" (Oct 20).

## Decisions
<!-- YYYY-MM-DD · decision · why (one line each) -->

## Buckets
### Current: TODO bucket name
Goal: TODO (one sentence)
- [ ] Slice 1: TODO (mode: prototype)
- [ ] Slice 2: TODO
- [ ] Bucket cleanup slice (only code this bucket actually used)

### Later (one line each — do not slice yet)
- TODO

## Cleanup
<!-- Ugliness noticed mid-slice goes here, not into the current diff. -->

## Log
<!-- Newest first: YYYY-MM-DD · slice · result · notes.
     Past ~30 lines, roll older entries into a short summary paragraph. -->
