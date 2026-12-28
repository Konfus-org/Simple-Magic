---
name: new-gem
description: Use when the work needs a new gem: a platform layer, a renderer, a logger or a different part that a project adds or replaces.
---

# New gem

A gem is a plugin: a dynamic library that the engine loads, reloads and unloads.

1. **Make sure that it must be a gem.** First look for a gem or a module that does the job, or can after a small change.
   A new gem is a decision. Get the user's yes.
2. **Copy `src/gems/template`** to `src/gems/<name>`. Name the gem for its role.
3. **Add the gem** as a target in `project.json` and as a name in the `gems` list of `build.sh`.
4. **Write the gem** as the [Code Standards](../../../docs/CODE_STANDARDS.md#gems) say.
5. **Build it:** `./build.sh <name>`.
6. **Run it:** `cd build && ./magic-qa --headless --frames 600`. The log shows `Loaded gem '<name>'`.
7. **Change the gem and build it again while the QA app runs.** The log shows `Hot reloaded gem '<name>'`.
