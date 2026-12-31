---
name: cleanup
description: Use when the user asks to simplify, clean up or review code, and before a branch merges. Makes code smaller and clearer with no change in behaviour.
---

# Cleanup

A cleanup makes code smaller, simpler and clearer. It does not change what the code does.

## Steps

1. **Find the target.** Name the files and the functions. Before a merge, the target is the diff of the branch.
2. **Read the target and its callers.** Write down the check that shows what the target does now.
3. **Find the changes,** in this order:
   1. Remove what [Simplest First](#simplest-first) forbids, and code that nothing calls.
   2. Merge what repeats. Use a function or a language feature that exists.
   3. Put a function with one caller back into its caller.
   4. Find a data shape that removes the special cases.
   5. Make deep nests flat with guard clauses and early returns.
   6. Make each name say what the thing is (the names document in [PROJECT.md](../../../PROJECT.md#documents)).
4. **Show the plan** for a target that the user named: each change in one line, and the lines that it removes.
5. **Make the changes.** Run the build command of [PROJECT.md](../../../PROJECT.md#commands) and the check from step 2.
6. **Report:** the net change in lines, and what you saw but did not change.

## Simplest First

These rules are for each change, not only for a cleanup.

- **Remove before you add.** First try to do the job with what exists: delete, merge or reuse.
- **Build the smallest change that can work.** Add more only when a check fails without it.
- **No flags, and no state that you can compute.** Do not keep a field that records what already occurred.
- **Each new thing has a caller in this change.** Public API that other code can use is the one exception.
- **No layer that only forwards calls.**
- **Do not guard against what cannot occur.**
- **The smaller diff wins.**
