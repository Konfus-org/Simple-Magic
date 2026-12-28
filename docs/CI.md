# Continuous integration

GitHub runs `.github/workflows/ci.yml` on each push, and on each pull request into `dev` or `main`. The macOS job
can wait a long time for a runner.

The workflow has one job for each of Linux, macOS and Windows. Each job does these steps:

1. It gets SDL 3 with `src/gems/SDL/deps.sh`, in a step of its own.
2. It runs `./build.sh`: it gets the pinned `c3c`, builds the QA app, runs the unit tests and builds each gem.
3. It runs `magic-qa --headless --frames 600` in `build/bin/<platform>/`, with no library path set.

## Branches

- Work starts on a branch from `dev`. The branch merges back into `dev` through a pull request.
- `main` takes only the merge of `dev`, through a pull request. That merge is a release.
- The name of a branch is `<type>/<feature>`, such as `fix/aligned-block-release`.
- The type is `feature`, `fix`, `refactor`, `docs`, `test`, `build` or `ci`.
- The feature is lower case, with `-` between words and no random suffix.
- The Linux, macOS and Windows jobs must pass before a merge.
- A direct commit on `dev` or `main` needs the user's yes and a subject that starts with `FORCE:`.

## What applies the rules

- The Branch job of the workflow fails a pull request with a bad branch name, and one into `main` that is not from `dev`.
- The `commit-msg` hook refuses a bad branch name and a direct commit on `dev` or `main`, for an agent only.
- The `commit-msg` hook also refuses a commit that names an agent as its author or co-author.
- The `pre-push` hook refuses a push to `dev` or `main`, for each person. `FORCE=1 git push` goes past it.
- The `post-merge` hook runs after a pull of `dev`. It deletes each local branch whose work `dev` holds.
- To turn the git hooks on, run `git config core.hooksPath .githooks` one time for each clone. A Claude Code session does it at its start.
- The rulesets in `.github/rulesets/` make GitHub apply the rules. They refuse a push to `dev` or `main`.
  They let a pull request merge only after the Branch, Linux, macOS and Windows jobs pass.
- A repository admin can go past the rulesets.

## Turn the rulesets on

GitHub applies a ruleset to a private repository only on a paid plan. A public repository needs no plan.

1. Make the repository public, or get GitHub Pro or GitHub Team for its owner.
2. Run `gh api repos/<owner>/<repo>/rulesets --input .github/rulesets/dev.json`.
3. Run the same command with `main.json`.

Until then, GitHub does not block a push or a merge. Only the git hooks and the Branch job apply the rules.
The rulesets name their checks by the names of the jobs. If you rename a job, change the rulesets too.

## Versions

`build.sh` sets the version of `c3c`. `src/gems/SDL/deps.sh` sets the version of SDL. The workflow uses the two
scripts, so it has no version of its own.

The workflow keeps `deps/` in a cache. The key of the cache changes when a `deps.sh` changes.

## Time limit

Each step of a job has its own time limit. A step that gets to its limit has a hang. Find the cause. Do not make
the limit longer.

The limit is on the step, so that the result names the step that hangs.

## A job that gets no runner

GitHub sometimes has too few macOS runners. It cancels a job that gets no runner in 15 minutes, and the run fails.

`.github/workflows/retry.yml` starts such a job again, up to 5 times for one run. It does not start a job again
that failed in a step.

GitHub runs this workflow only from the file on `main`. A change to it has no effect before a release.
