---
name: cite-sources
description: Use when code implements a method from a paper, a talk, a different engine or a reference implementation, or takes a value from one.
---

# Cite sources

Code names the source of each method and each value that it takes from a different work.

1. **Find each source:** a paper, a talk, a technique of a different engine, or a reference implementation.
2. **Open the source.** Read it before you name it. Do not write a link that you did not open.
3. **Write the citation** in the doc comment of the function or the type, or in the `//` comment above the block.
4. **Give these four parts:**
   - The author or the project.
   - The title, or the file and the name of the thing in the source.
   - The version, the tag or the commit. For a paper or a talk, give the year.
   - The link to that exact version, not to a branch.

   ```c3
   // After SDL's SDL_GetPerformanceCounter (src/timer/SDL_timer.c, SDL 3.4.16,
   // https://github.com/libsdl-org/SDL/blob/release-3.4.16/src/timer/SDL_timer.c).
   ```
5. **Keep the citation correct.** When the code moves to a newer version of its source, change the version and the link.
