---
name: finish
description: Use when the user says "finish", or asks to merge a branch or to open a pull request. Runs the checks one time and gets the branch ready for dev.
---

# Finish

Do these steps one time for the branch, in this order.

1. **Pull.** Commit your work. Merge `dev` into the branch.
2. **Clean up.** Do the cleanup skill on the diff of the branch, and commit.
3. **Get QA.** Do the qa skill in a fresh context, such as a subagent. Fix each finding at its cause, and commit.
   Get QA again until it gives `VERDICT: PASS`.
4. **Validate.** Run `./build.sh`, then `cd build/bin/<platform> && ./magic-qa --headless --frames 600`.
5. **Write the summary:**
   - What changed and why.
   - What you did not check.
   - Each public thing that you added, and its test.
6. **Ask for the pull request:** "Is `<branch>` complete? Can I open the pull request into `dev`?" Wait for the yes.
7. **Open the pull request.** CI must pass on Linux, macOS and Windows before the merge.
8. **Propose the next work** in one line, and stop.
