# Continuous integration

GitHub runs `.github/workflows/ci.yml` on each push.

The workflow has one job for each of Linux, macOS and Windows. Each job does these steps:

1. It installs the pinned `c3c` and SDL 3.
2. It runs `./build.sh`: the build of the QA app, the unit tests and the build of each gem.
3. It runs `magic-qa --headless --frames 600`.

## The merge into `main`

- `main` changes only through a pull request.
- The Linux, macOS and Windows jobs must pass before the merge.
- A direct commit on `main` needs the user's yes and a subject that starts with `FORCE:`.

## Versions

The workflow file sets the versions of `c3c` and SDL. Change a version there and in the README in the same change.

## Time limit

Each job stops after 15 minutes. A job that gets to this limit has a hang. Find the cause. Do not make the limit longer.
