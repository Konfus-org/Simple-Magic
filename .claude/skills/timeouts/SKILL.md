---
name: timeouts
description: Use before you run a build, a test, an app or a different command that can hang. Each command gets a time limit.
---

# Timeouts

Do not run a command without a time limit.

1. Give each command a limit: the timeout of the shell tool, or `timeout -k 10 <seconds> <command>`.
2. Use the limit that [PROJECT.md](../../../PROJECT.md#commands) gives for the command.
   For a different command, use 10 minutes. For a new line in that table, make the limit about two times the usual time.
3. Run an app that does not stop on its own only with a limit.
4. If a command gets to its limit:
   1. Stop the command and each process that it started.
   2. Tell the user what ran, for how long, and its last output.
   3. If the output shows progress, run it one more time with a limit two times larger.
   4. If it gets to the limit again, the hang is a bug. Use the investigate skill. Do not make the limit larger again.
