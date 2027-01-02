# Agent guidelines

These rules apply to each task. Use a skill in `.claude/skills/` when its trigger fits.

## Always

- **Get a yes before the first edit.** Use the kickoff skill: go over the design with the user, propose the plan and
  wait. Feedback is not a yes, also when it asks for a change. Put it in the plan, show the plan and ask again.
- **One change, one topic.** If a request needs more than one logical change, propose the split first.
- **Ask before a decision that is hard to reverse:** a public API, the gem ABI, a new dependency or a new module.
- **Do not change `ABI_VERSION` before the user says so.** When a change breaks the gem ABI, you can recommend a new
  version in the summary.
- **Rebuild each gem after a change of the gem ABI,** in each configuration that has a folder in `build/bin`. The version
  stays the same, so the engine does not refuse an old gem, which then reads the wrong memory.
- **Fix the cause.** Do not make a test weaker, skip it or delete it. Do not hide a warning or a fault.
- **Fix the copies.** If the same bug is in other places, fix them in the same change.
- **Simplest first.** Follow [Simplest First](.claude/skills/cleanup/SKILL.md#simplest-first).
- **New behaviour gets a unit test.** For a fix, write the test first and see it fail ([Tests](docs/TESTS.md)).
- **Run `./build.sh` before you say that the work is complete.** It must show no warning and no failed test.
- **Give each command a time limit** (the timeouts skill).
- **Make one work branch from `dev`.** Make each feature branch from the work branch, and merge it back there. When all
  the work is done and reviewed, one merge takes the work branch into `dev`. `main` takes only the merge of `dev`
  ([CI](docs/CI.md#branches)).
- **Name the branch `<type>/<feature>`,** such as `fix/aligned-block-release`. If the session gives you a different
  name, rename the branch before the first commit.
- **Do not commit on `dev` or `main`.** They change only through a pull request that CI passed.
  The one exception: the user tells you to, and the subject starts with `FORCE:`.
- **A commit does not name an agent.** Do not add a `Co-Authored-By` line or a "Generated with" line to a commit
  or a pull request. The author of a commit is the user, not Claude.
- **Open Plannotator at the end of each branch and of each slice of work,** so that the user can review the diff
  ([Open the review](.claude/skills/finish/SKILL.md#open-the-review)). Do not start the next slice before the user
  approves this one.
- **Stop and report** when the same fix failed two times, or when the work leaves the request.
- **Docs and comments say why, not what** (the ste-docs skill).

## Before you edit

| Document | Read |
| --- | --- |
| [README](README.md) | When you do not know what Magic is, or how it works |
| [Project facts](PROJECT.md) | Before you run a command, and when a skill refers to it |
| [Contributing](CONTRIBUTING.md) | Before you build, or change `build.sh` or a `deps.sh` |
| [Code Standards](docs/CODE_STANDARDS.md) | Before you edit a `.c3` file, or when you do not know where a thing is |
| [Tests](docs/TESTS.md) | Before you run or change a test |
| [CI](docs/CI.md) | Before you change the workflow |
| [Mods](docs/MODS.md) | Before you plan support for mods, or change which files a release has |

## Writing

Write replies, docs and comments in Simplified Technical English (the ste-docs skill).

- Give the result first, in one sentence. Then give only what the reader needs.
- Write short sentences in the active voice, with one topic each.
- Use one name for one thing: the name that the code uses.
- Use a list for separate items and a table to compare items.
- Do not repeat what the user can see.
- End with one question or one next step, if there is one.

## Glossary

| Term | Meaning |
| --- | --- |
| gem | A plugin: a dynamic library that the engine loads, reloads and unloads. |
| hook | A function of a gem or a program that the engine calls, such as `on_load`. |
| Api | A table of functions that a gem can replace, such as `platform::WindowApi`. |
| level | A simpler version of a model, which the gem `lod` shows when the model is far from the camera. |
| serializer | The functions that load and save the assets of one type from one file format. |
| baker | A function that changes an asset before the app uses it, or adds more assets, such as the levels of a model. A type can have more than one. |
| trait | Data that a gem adds to an asset, in the `.meta` file of the asset, such as `lod::Lod`. An entity has components, an asset has traits. |
| domain | An asset: a part of a world, whose entities load and unload as one, such as a house or a forest. |
| chunk | A place in the world where the gem `world_streaming` loads a domain when the camera of a player comes near. |
| hot reload | The engine swaps one gem while the app runs. The state slot of the gem stays. |
| warm reload | The engine closes the app and opens it again in the same process. |
| QA app | `magic-qa`: the test program that runs the engine with each gem. |
| Machine | The fake platform, renderer and gem folder of one unit test. |
