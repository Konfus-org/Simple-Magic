---
name: finish
description: Use when the user says "finish", or asks to merge a branch or to open a pull request. Runs the checks one time and gets the branch ready for the merge.
---

# Finish

[PROJECT.md](../../../PROJECT.md) gives the commands, and the base branch that the work merges into.

Do these steps one time for the work branch, in this order. A feature branch needs only two of them before it merges
into its work branch: the build must pass, and the user must approve [the review](#open-the-review).

1. **Pull.** Commit your work. Merge each feature branch into the work branch, then merge the base branch into it.
2. **Clean up.** Do the cleanup skill on the diff of the branch, and commit.
3. **Get QA.** Do the qa skill in a fresh context, such as a subagent. Fix each finding at its cause, and commit.
   Get QA again until it gives `VERDICT: PASS`.
4. **Validate.** Run the build command, then the run command.
5. **[Open the review](#open-the-review)** and wait until the user approves the diff.
6. **Write the summary:**
   - What changed and why.
   - What you did not check.
   - Each public thing that you added, and its test.
7. **Ask for the pull request:** "Is `<branch>` complete? Can I open the pull request into `<base>`?" Wait for the yes.
8. **Open the pull request.** CI must pass before the merge.
9. **Propose the next work** in one line, and stop.

## Open the review

Do this at the end of each branch, and at the end of each slice of a large branch.

1. Run `plannotator review --git --base <base> --json` in the folder of the branch, as a background command with a
   limit of 2 hours. For a branch on top of a different branch, give that branch to `--base`.
2. Tell the user what the review shows. Then wait for the decision, and do not change the diff before it comes.
3. Read the `decision`:
   - `approved`: go on. A note in it is advice.
   - `annotated`: this is feedback, not a yes. Give a verdict for each note, propose the changes and wait for a yes
     (the kickoff skill). Then make the changes and open the review again.
   - `dismissed`: the user gave no decision. Ask.
