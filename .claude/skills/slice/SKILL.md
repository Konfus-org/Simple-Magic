---
name: slice
description: Write a task brief for the next slice in PLAN.md and plan it before any edits. Use at the start of every slice, or when the user asks for new work.
---

# Slice

1. Read PLAN.md. Pick the next unchecked slice in the current bucket, or the
   one the user named. If the request isn't in PLAN.md, propose adding it.
2. Check it against the size limits in AGENTS.md. If it's too big, say so
   plainly and propose 2–4 smaller slices instead. Stop there until the user
   picks one.
3. Check it against the North Star and Decisions. Flag any drift, and flag
   any public API (`core/include/magic/`), dependency, gem, or format change.
4. Read only the code needed, then write the brief:

```markdown
## Slice: <verb + observable result>
Mode: spike | prototype | production
Time-box: <e.g. 1 session>

Goal: <one sentence — what the user can see or run when done>
Why now: <which bucket goal this moves forward>

In scope:
- <files/modules>

Out of scope (do NOT do):
- <tempting adjacent work, named explicitly>

Done when:
- [ ] <runnable check: command, click path, or named test>
- [ ] `cmake --build --preset msvc-debug` clean (no warnings) and `ctest --preset msvc-debug` passes
- [ ] PLAN.md log entry written

Approach: <3–5 bullets>
Open questions / hard-to-reverse decisions: <list, or "none">
```

5. Make no edits. Wait for the user to approve, trim, or split.
