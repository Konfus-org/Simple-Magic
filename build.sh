#!/usr/bin/env bash
# Builds the engine's QA app and the test gems, runs the unit tests and builds
# every gem into build/Gems. Needs c3c (0.8.x) on PATH, or C3C pointing at it.
#
#   SDL3_LIB_DIR=/path/to/sdl3/lib ./build.sh   # if SDL3 is not installed system-wide
#   ./build.sh --no-sdl                         # skip the SDL gems
set -euo pipefail
cd "$(dirname "$0")"

C3C="${C3C:-c3c}"
sdl_args=()
if [[ -n "${SDL3_LIB_DIR:-}" ]]; then sdl_args=(-L "$SDL3_LIB_DIR"); fi

gems=(template filelog)
if [[ "${1:-}" != "--no-sdl" ]]; then gems+=(SDL_base SDL_platform SDL_gpu); fi

"$C3C" build magic-qa
# The unit tests need nothing built and nothing on disk.
"$C3C" test magic-tests
# The integration tests load real gems: the probes from build/TestGems and CLI from build/Gems.
"$C3C" build probe-hot
"$C3C" build probe-warm
"$C3C" build probe-dependent
"$C3C" build CLI
"$C3C" test magic-integration
for gem in "${gems[@]}"; do
	"$C3C" build "$gem" "${sdl_args[@]}"
done

echo
echo "Run it:  cd build && ./magic-qa   (add LD_LIBRARY_PATH=\$SDL3_LIB_DIR if SDL3 is not installed)"
