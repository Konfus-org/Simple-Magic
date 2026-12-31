---
name: investigate
description: Use when something is broken, fails or hangs and the cause is not known. Find the cause before you fix it.
---

# Investigate

Find the cause first. Then fix it.

1. **Say what is wrong:** what occurs, what must occur, and where. If you cannot say both, ask.
2. **Reproduce it** with the smallest run that shows it: one unit test, or the run command of
   [PROJECT.md](../../../PROJECT.md#commands).
   If it does not occur again, say what you ran and ask for the steps. Do not fix what you did not see fail.
3. **Read the evidence** before the code: the log of the run and the CI log. Start at the first error.
4. **Find the cause.** Follow the data back from where it is wrong to where it first goes wrong.
   - Test one idea at a time, with the cheapest check.
   - Before you change code, write the cause in one sentence, with its `file:line`.
5. **Write a test that fails** because of the cause (the tests document in [PROJECT.md](../../../PROJECT.md#documents)).
6. **Fix the cause,** not the place where it shows. Fix its copies too.
7. If a fix fails two times, stop. Report what you tried and what you saw.
