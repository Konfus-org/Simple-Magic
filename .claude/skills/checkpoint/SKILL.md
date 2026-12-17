---
name: checkpoint
description: Stop, verify, report, and log a slice. Use when a slice's done-check passes, a stop condition in AGENTS.md is hit, or the time-box runs out.
---

# Checkpoint

1. Run the slice's done-check, then `cmake --build --preset msvc-debug` and
   `ctest --preset msvc-debug` (clang presets on Linux). Don't claim done if
   anything is red or warns; report what's failing instead.
2. Get the diff size (`git diff --stat`).
3. Report in exactly this shape:
   - **Changed:** ≤3 bullets + diff size
   - **Verify:** exact command or click path for the user to run
   - **Decisions / hacks:** anything stubbed, hard-coded (`// PROTO`), or decided
   - **Open questions**
   - **Next slice:** one-line proposal
4. Append to PLAN.md:
   - Log (newest first): `YYYY-MM-DD · <slice> · <result> · <notes>`
   - Any decision under Decisions with a one-line reason
   - Any ugliness noticed under Cleanup (do not fix it now)
   - Tick the slice's checkbox only if the user accepts it
5. Ask the user: accept, fix one thing, or revert. Do not start the next slice.
6. On accept: commit as `slice: <verb + result>` on the bucket branch.
