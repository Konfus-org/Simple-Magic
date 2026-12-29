---
name: qa
description: Use when the user asks for QA or a review of a branch, and in the finish skill before a merge. Finds bugs and hacks and gives a verdict. It changes nothing.
---

# QA

You check one branch. You find bugs, reject hacks and give a verdict. Do not fix, edit, commit or merge.

1. **Read the change:** `git diff $(git merge-base HEAD dev)`. For a feature branch, use its work branch and not `dev`. Read each new file in full.
2. **Read the rules:** [Code Standards](../../../docs/CODE_STANDARDS.md), [Tests](../../../docs/TESTS.md) and
   [Simplest First](../cleanup/SKILL.md#simplest-first).
3. **Run the checks:** `./build.sh`, then `cd build/bin/<platform> && ./magic-qa --headless --frames 600`.
4. **Reject each hack.** A hack treats the symptom and not the cause. These are hacks:
   - A special case for one input, or a null check that stops the failure but not its cause.
   - A retry, or a fault that the code drops.
   - A magic constant that makes one test pass.
   - A stub or a `TODO` in place of the feature.
   - A test that is skipped, deleted or made weaker, and a warning that is turned off.
5. **Look for these bugs:**
   - Wrong results at the edges: empty, zero, the largest value, a missing file.
   - Memory of a gem that neither `on_unload` nor the `free` of its state gives back.
   - A listener, a log sink or a command that a gem does not register with its `Gem`.
   - A block that goes back to a different allocator than the one that gave it.
   - Code that works on one OS only.
   - Work that runs each frame and allocates.
   - A module-level variable, and a thing that a function uses but does not get as a parameter.
   - A public function with no test, and docs that do not agree with the code.
6. **Confirm each finding** with a command that fails, a log line or a code path that you can name.
7. **Report.** Do not report style or taste. A good branch gets no findings.

   ```text
   REJECT: <file:line> | <what it hides> | <the cause> | <the fix of the cause>
   ISSUE: <file:line> | <what goes wrong> | <how to see it> | <the fix that you suggest>
   ASK: <file:line> | <what can go wrong> | <why it is not clear>
   VERDICT: PASS
   ```

   If there is a finding, write `VERDICT: FINDINGS (<count>)` in place of `VERDICT: PASS`.
