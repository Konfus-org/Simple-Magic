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

# The rules of "Text" in docs/CODE_STANDARDS.md, Layout. Prints each file that breaks a rule.
check_layout() {
    local bad=0 tab cr
    tab="$(printf '\t')"; cr="$(printf '\r')"
    report() { # <what is wrong> <the files>
        [[ -z "$2" ]] && return 0
        echo "$1:" >&2; echo "$2" | sed 's/^/    /' >&2; bad=1
    }
    report "A tab (indent with 4 spaces)" "$(git grep -Il "$tab" -- . || true)"
    report "A Windows line ending (use LF)" "$(git grep -Il "$cr" -- . || true)"
    report "A space at the end of a line" "$(git grep -Il -E ' +$' -- '*.c3' '*.sh' '*.yml' '*.json' || true)"
    report "A line of more than 120 characters" "$(git grep -In -E '^.{121,}' -- '*.c3' | cut -d: -f1,2 || true)"
    report "No line ending at the end of the file" \
        "$(git ls-files '*.c3' '*.sh' '*.yml' '*.json' '*.md' | while read -r f; do [[ -n "$(tail -c1 "$f")" ]] && echo "$f"; done || true)"
    report "Two blank lines together" \
        "$(git ls-files '*.c3' | while read -r f; do awk '/^$/{if(++b==2){print FILENAME;exit}} !/^$/{b=0}' "$f"; done || true)"
    report "No doc comment on the first line" \
        "$(git ls-files 'src/*.c3' 'gems/*.c3' | while read -r f; do [[ "$(head -c2 "$f")" != "<*" ]] && echo "$f"; done || true)"
    [[ $bad -eq 0 ]] || exit 1
}

gems=(template filelog)
if [[ "${1:-}" != "--no-sdl" ]]; then gems+=(SDL_base SDL_platform SDL_gpu); fi

if [[ $# -gt 0 && "$1" != "--no-sdl" ]]; then
    gems=("$@") # Just the gems named: the way to rebuild one while the app runs.
else
    check_layout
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
