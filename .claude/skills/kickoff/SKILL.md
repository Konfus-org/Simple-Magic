---
name: kickoff
description: Interview the user to set the North Star and buckets in PLAN.md. Use when starting the project, starting a new bucket, or when PLAN.md has no North Star.
---

# Kickoff

1. Read PLAN.md and AGENTS.md. Skim the repo layout so questions are concrete.
2. Interview the user **one question at a time**. Cover, in order:
   - What is this work for? (A specific tiny game/toy, or a learning goal?)
   - What is the one decision or outcome it should drive?
   - What's the first thing a player/user does? What does "it works" look like?
   - What's the scariest unknown? (Candidate for an early spike.)
   - What's explicitly out of scope for now?
   Push back if answers describe several projects at once; ask which one first.
3. Summarize the North Star in 3 lines and ask for confirmation.
4. Propose 3–5 buckets, ordered by risk (scariest unknown early), each with a
   one-sentence goal. Ask the user to confirm or reorder.
5. Slice **only the first bucket** into slices that meet the size limits in
   AGENTS.md. Leave later buckets as one line each.
6. Write North Star, any decisions, and buckets into PLAN.md; correct
   "Where the code is today" if it's wrong. Show the diff.
7. Stop. Propose the first slice and wait.
