#!/usr/bin/env bash
# Builds the engine's QA app, runs the unit tests and builds every gem into
# build/Gems. Needs c3c 0.8.7 on PATH, or C3C pointing at it.
#
#   SDL3_LIB_DIR=/path/to/sdl3/lib ./build.sh   # if SDL3 is not installed system-wide
#   ./build.sh --no-sdl                         # skip the SDL gems
#   ./build.sh template filelog                 # rebuild just those gems
set -euo pipefail
cd "$(dirname "$0")"

C3C="${C3C:-c3c}"
sdl_args=()
if [[ -n "${SDL3_LIB_DIR:-}" ]]; then sdl_args=(-L "$SDL3_LIB_DIR"); fi

# A gem carries its own copy of the engine core. On Linux its calls into that
# copy have to be bound inside the gem, or they land in the host's; macOS and
# Windows bind them that way already.
gem_args=()
if [[ "$(uname -s)" == Linux ]]; then gem_args=(-z -Bsymbolic); fi

gems=(template filelog)
if [[ "${1:-}" != "--no-sdl" ]]; then gems+=(SDL_base SDL_platform SDL_gpu); fi

if [[ $# -gt 0 && "$1" != "--no-sdl" ]]; then
    gems=("$@") # Just the gems named: the way to rebuild one while the app runs.
else
    # Spaces only (docs/CODE_STANDARDS.md, Layout).
    if git grep -Il "$(printf '\t')" -- . >/dev/null 2>&1; then
        echo "These files have a tab. Indent with 4 spaces:" >&2
        git grep -Il "$(printf '\t')" -- . >&2
        exit 1
    fi
    "$C3C" build magic-qa
    # The unit tests need nothing built and nothing on disk.
    "$C3C" test magic-tests
fi
for gem in "${gems[@]}"; do
    # The ${x[@]+...} form is for macOS's bash 3, where an empty array counts as unset.
    "$C3C" build "$gem" ${gem_args[@]+"${gem_args[@]}"} ${sdl_args[@]+"${sdl_args[@]}"}
done

echo
echo "Run it:  cd build && ./magic-qa   (add LD_LIBRARY_PATH=\$SDL3_LIB_DIR if SDL3 is not installed)"
