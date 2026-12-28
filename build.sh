#!/usr/bin/env bash
# Builds the engine's QA app, runs the unit tests and builds every gem into
# build/Gems. Gets what the build needs and puts it in deps/: c3c, and what each gem names
# in the deps.sh of its folder.
#
#   ./build.sh --no-sdl                         # skip the SDL gems
#   ./build.sh template filelog                 # rebuild just those gems
#   C3C=/path/to/c3c ./build.sh                 # use that c3c, and do not get one
set -euo pipefail
cd "$(dirname "$0")"

C3C_VERSION=0.8.7

# Gets the pinned c3c and puts it in deps/c3c, unless it is there.
get_c3c() {
    local dir=deps/c3c tmp=deps/c3c.tmp base="https://github.com/c3lang/c3c/releases/download/v$C3C_VERSION"
    [[ "$(cat "$dir/version" 2>/dev/null || true)" == "$C3C_VERSION" ]] && return 0
    echo "Getting c3c $C3C_VERSION into $dir" >&2
    rm -rf "$dir" "$tmp"
    mkdir -p "$tmp"
    case "$(uname -s)" in
        Linux) curl -fsSL "$base/c3-linux.tar.gz" | tar -xz -C "$tmp" ;;
        Darwin) curl -fsSL -o "$tmp/c3.zip" "$base/c3-macos.zip" && unzip -q "$tmp/c3.zip" -d "$tmp" ;;
        *)
            # Git Bash has no unzip on some machines. Windows has a tar that reads a zip.
            curl -fsSL -o "$tmp/c3.zip" "$base/c3-windows.zip"
            "$SYSTEMROOT/System32/tar.exe" -xf "$tmp/c3.zip" -C "$tmp"
            ;;
    esac
    # The compiler finds its standard library next to itself, so its folder moves as one.
    mv "$(dirname "$(find "$tmp" -type f \( -name c3c -o -name c3c.exe \) | head -n 1)")" "$dir"
    rm -rf "$tmp"
    chmod +x "$dir"/c3c*
    # The version file is the last thing written, so a download that stopped part way starts again.
    echo "$C3C_VERSION" > "$dir/version"
}
if [[ -z "${C3C:-}" ]]; then
    get_c3c
    C3C=deps/c3c/c3c
fi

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
        "$(git ls-files 'src/*.c3' | while read -r f; do [[ "$(head -c2 "$f")" != "<*" ]] && echo "$f"; done || true)"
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
    # A gem gets its own third-party libraries: the deps.sh of its folder prints the c3c arguments that link to them.
    # The target `<folder>_<part>` is in the folder `src/gems/<folder>`.
    deps_args=()
    deps_script="src/gems/${gem%%_*}/deps.sh"
    if [[ -f "$deps_script" ]]; then
        deps_output="$(bash "$deps_script")"
        while IFS= read -r arg; do [[ -n "$arg" ]] && deps_args+=("$arg"); done <<< "$deps_output"
    fi
    # The ${x[@]+...} form is for macOS's bash 3, where an empty array counts as unset.
    "$C3C" build "$gem" ${gem_args[@]+"${gem_args[@]}"} ${deps_args[@]+"${deps_args[@]}"}
done

echo
echo "Run it:  cd build && ./magic-qa   (first add deps/SDL3/lib to PATH, or to LD_LIBRARY_PATH on Linux and macOS)"
