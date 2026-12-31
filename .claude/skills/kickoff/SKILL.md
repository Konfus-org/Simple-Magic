---
name: kickoff
description: Use before the first edit of each change to behaviour, a public API, the binary interface, a rule or the structure of the code, also when the request looks clear or small. Goes over the design with the user and waits for a yes.
---

# Kickoff

Do not edit a file, make a branch or change git state before step 6. You can read and search.

1. **Read the request again.** List each separate topic in it. A question from the user needs an answer, not an edit.
2. **Read the code that the request touches,** so that your questions are about real code.
3. **Ask what you cannot find in the code,** one question at a time. Ask about the goal, what is out of scope, and what
   "it works" looks like. Skip a question that the user already answered.
4. **Propose the plan:**
   - The goal, in one sentence.
   - Each change, with the files that it touches. Give each topic its own branch.
   - Each decision that is hard to reverse, with the other option and what each one costs.
   - What stops working, and which tests change or go.
   - How you will check the result.
5. **Ask for a yes, and stop.** Only a clear yes to the plan as it is now starts the work. These are not a yes:
   - A question, a complaint or an opinion about the design.
   - Feedback that asks for a change, selects an option or gives a better idea.
   - A note from a Plannotator review.

   For each of them, go back to step 4: put the feedback in the plan, show what changed and ask again.
6. **Do the work of the plan, and no more.** If the plan must change, stop and go back to step 4.
   Feedback that comes during the work also changes the plan.
7. **Open the review** at the end of the branch, and of each slice of a large branch
   ([Open the review](../finish/SKILL.md#open-the-review)).

A fix of a typo or a comment needs no kickoff. For a bug with an unknown cause, use the investigate skill first.
