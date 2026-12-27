# Continuous integration

GitHub runs `.github/workflows/ci.yml` on each push, and on each pull request into `dev` or `main`.

The workflow has one job for each of Linux, macOS and Windows. Each job does these steps:

1. It installs the pinned `c3c` and SDL 3.
2. It runs `./build.sh`: the build of the QA app, the unit tests and the build of each gem.
3. It runs `magic-qa --headless --frames 600`.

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
- The `pre-push` hook refuses a push to `dev` or `main`, for each person. `FORCE=1 git push` goes past it.
- The `post-merge` hook runs after a pull of `dev`. It deletes each local branch whose work `dev` holds.
- To turn the git hooks on, run `git config core.hooksPath .githooks` one time for each clone. A Claude Code session does it at its start.
- GitHub does not block a push or a merge on the plan of this repository. The rules hold only if each person follows them.

## Versions

The workflow file sets the versions of `c3c` and SDL. Change a version there and in the README in the same change.

## Time limit

Each job stops after 15 minutes. A job that gets to this limit has a hang. Find the cause. Do not make the limit longer.
