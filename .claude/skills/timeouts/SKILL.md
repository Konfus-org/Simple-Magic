---
name: timeouts
description: Use before you run a build, a test, the QA app or a different command that can hang. Each command gets a time limit.
---

# Timeouts

Do not run a command without a time limit.

1. Give each command a limit: the timeout of the shell tool, or `timeout -k 10 <seconds> <command>`.
2. Make the limit about two times the usual time of the command.

   | Command | Limit |
   | --- | --- |
   | `./build.sh` | 10 minutes |
   | `deps/c3c/c3c test magic-tests` | 3 minutes |
   | `magic-qa --headless --frames 600` | 1 minute |
   | A different command | 10 minutes |

3. Run the QA app without `--frames` only with a limit. It does not stop on its own.
4. If a command gets to its limit:
   1. Stop the command and each process that it started.
   2. Tell the user what ran, for how long, and its last output.
   3. If the output shows progress, run it one more time with a limit two times larger.
   4. If it gets to the limit again, the hang is a bug. Use the investigate skill. Do not make the limit larger again.
