# Continuous integration

GitHub runs `.github/workflows/ci.yml` on each push. The macOS job can wait a long time for a runner.

The workflow has one job for each of Linux, macOS and Windows. Each job does these steps:

1. It gets the libraries of the gems with each `src/gems/*/deps.sh`, in a step of its own. The one of Filament also
   gets the pinned `c3c`, for its shader tool. The Linux job gets clang first.
2. It runs `./build.sh`: it builds the QA app and the samples, runs the unit tests and builds each gem.
3. It runs `magic-qa` and `cubes`, each with `--headless --frames 600`, in `build/bin/<platform>/`, with no library path set.

GitHub runs `.github/workflows/branch.yml` on each pull request into `dev` or `main`. It has the Branch job, which
checks the branch of the pull request.

A pull request shows the jobs of the two workflows: the Linux, macOS and Windows jobs come from the push of its
branch. Each job is in a workflow that runs it each time. A job that a workflow skips for one event shows as a
skipped check, and a skipped job of a matrix shows no name.

## Branches

- Work starts on a work branch from `dev`. Each topic of the work has a feature branch from the work branch, and
  merges back into it. The work branch merges into `dev` one time, through a pull request, when all the work is done.
- A work with only one topic needs no feature branch.
- `main` takes only the merge of `dev`, through a pull request. That merge is a release.
- `dev` always holds each commit of `main`. After a release, merge `main` into a branch from `dev`, and merge that
  branch into `dev` with a merge commit. A squash loses the link to `main`.
- The name of a work branch or a feature branch is `<type>/<feature>`, such as `fix/aligned-block-release`.
- The type is `feature`, `fix`, `refactor`, `docs`, `test`, `build` or `ci`.
- The feature is lower case, with `-` between words and no random suffix.
- The Linux, macOS and Windows jobs must pass before a merge.
- A direct commit on `dev` or `main` needs the user's yes and a subject that starts with `FORCE:`.

## What applies the rules

- The Branch job fails a pull request with a bad branch name, and one into `main` that is not from `dev`.
- The `commit-msg` hook refuses a bad branch name and a direct commit on `dev` or `main`, for an agent only.
- The `commit-msg` hook also refuses a commit that names an agent as its author or co-author.
- The `pre-push` hook refuses a push to `dev` or `main`, for each person. `FORCE=1 git push` goes past it.
- The `post-merge` hook runs after a pull of `dev`. It deletes each local branch whose work `dev` holds.
  It also warns when `main` or `origin/main` has a commit that `dev` does not have.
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

`tools/c3c.sh` sets the version of `c3c`. The `deps.sh` of a gem sets the version of its library. `ci.yml` uses these
scripts, so it has no version of its own.

`ci.yml` keeps `deps/` in a cache. The key of the cache changes when `ci.yml` changes, or a file that makes a library
of a gem: its `deps.sh`, its `CMakeLists.txt`, its wrapper or the shaders in it.

## Time limit

Each step of a job has its own time limit. A step that gets to its limit has a hang. Find the cause. Do not make
the limit longer.

The limit is on the step, so that the result names the step that hangs.

## A job that gets no runner

GitHub sometimes has too few macOS runners. It cancels a job that gets no runner in 15 minutes, and the run fails.

`.github/workflows/retry.yml` starts such a job of `ci.yml` again, up to 5 times for one run. It does not start a
job again that failed in a step. It does not watch `branch.yml`, which has no macOS job.

GitHub runs this workflow only from the file on `main`. A change to it has no effect before a release.
