---
name: retro
description: Use when the user asks for a retro, or what to improve in the rules after a task went wrong.
---

# Retro

1. **Collect what occurred.** Read the conversation and the git log. Find these facts:
   - What the user asked for, and what you built.
   - What the user corrected.
   - What QA or CI found more than one time.
2. **Find the cause in the docs.** Find the rule that let it occur: it is absent, not clear or hidden.
   Delete or sharpen a rule before you add one.
3. **Propose three edits or fewer.** For each edit, give the file, the lines before and after, and what it prevents.
4. When the user approves, make the edits.
