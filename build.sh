#!/usr/bin/env bash
# Builds the engine's QA app, the samples and every gem into build/bin/<system>-clang-<processor>-<configuration>,
# such as build/bin/win-clang-x64-debug, and runs the unit tests. That folder holds only what the app needs to run.
# Gets what the build needs and puts it in deps/: c3c, and what each gem names in the deps.sh of its folder.
#
#   ./build.sh --optimized                      # or --release; --debug is the default
#   ./build.sh --no-sdl                         # skip the SDL gems
#   ./build.sh --no-filament                    # skip the renderer, whose package for Windows is 830 MB
#   ./build.sh template cubes                   # rebuild just those gems and samples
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
        Darwin)
            curl -fsSL -o "$tmp/c3.zip" "$base/c3-macos.zip"
            unzip -q "$tmp/c3.zip" -d "$tmp"
            ;;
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

# The rules of "Text" and the ban on the I/O of the standard library, from docs/CODE_STANDARDS.md.
# Prints each file that breaks a rule.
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
    # Not \b, because the git of macOS reads it as the letter b.
    local start='(^|[^[:alnum:]_])' end='([^[:alnum:]_]|$)'
    report "I/O, time or OS calls of the standard library (use the platform module and the log)" \
        "$(git grep -InE "$start((io|libc|file|path|thread|datetime)::|std::(io|os|time|thread)$end|libc *[,;])" \
            -- '*.c3' ':!src/core/platform/' | cut -d: -f1,2 || true)"
    [[ $bad -eq 0 ]] || exit 1
}

# The arguments: a configuration, --no-sdl, --no-filament, or the names of gems and samples.
config=debug
sdl=yes
filament=yes
named=()
for arg in "$@"; do
    case "$arg" in
        --debug | --optimized | --release) config="${arg#--}" ;;
        --no-sdl) sdl=no ;;
        --no-filament) filament=no ;;
        -*)
            echo "Unknown option '$arg'." \
                "The options are --debug, --optimized, --release, --no-sdl and --no-filament." >&2
            exit 1
            ;;
        *) named+=("$arg") ;;
    esac
done

# What each configuration gives to c3c. Debug and optimized keep the checks of the compiler and a console.
# Release is what a person who is not a developer gets: no checks, no console window, and the C runtime
# that Windows users have. The other two use the debug C runtime, which only a developer machine has.
case "$config" in
    debug) config_args=(-O0) ;;
    optimized) config_args=(-O1) ;;
    release) config_args=(-O3 --wincrt=dynamic) ;;
esac

# The name of this system and processor, such as win-clang-x64. c3c makes its code with LLVM, as clang does.
case "$(uname -s)" in Linux) os=linux ;; Darwin) os=macos ;; *) os=win ;; esac
case "$(uname -m)" in arm64 | aarch64) arch=arm64 ;; *) arch=x64 ;; esac
# out holds only what a person needs to run the app, so the folder can go into a zip as it is.
# obj holds each other file of the build: the unit tests, the object files, and the .pdb and .lib files of Windows.
out="build/bin/$os-clang-$arch-$config"
obj="build/obj/$os-clang-$arch-$config"

# In release the app is a Windows app with no console window. The linker sets that, so the `main` of a program
# stays the same in each configuration and gets the same arguments. A gem is a library and has no subsystem.
app_args=()
if [[ "$config" == release && "$os" == win ]]; then app_args=(-z -subsystem:windows -z -entry:wmainCRTStartup); fi

# Builds one target into a folder. <target> <folder> [more c3c arguments]
build_target() {
    local target="$1" dir="$2" side=()
    shift 2
    # On Windows the linker puts the .pdb next to the output and the .lib in the current folder. Send them to obj.
    if [[ "$os" == win ]]; then side=(-z "-pdb:$obj/$target.pdb" -z "-implib:$obj/$target.lib"); fi
    # The ${x[@]+...} form is for macOS's bash 3, where an empty array counts as unset.
    "$C3C" build "$target" --output-dir "$dir" --build-dir "$obj" --no-headers "${config_args[@]}" \
        ${side[@]+"${side[@]}"} "$@"
}

# Builds one sample beside the QA app, so that it uses the same gems, and copies its assets. The shaders in the copy are
# compiled. <sample>
build_sample() {
    build_target "$1" "$out" ${app_args[@]+"${app_args[@]}"}
    # First without the assets of an older build, because one that has a new name would be there two times.
    rm -rf "${out:?}/Assets/$1"
    mkdir -p "$out/Assets/$1"
    cp -R "samples/$1/Assets/." "$out/Assets/$1/"
    if [[ "$filament" == yes ]]; then bash src/gems/filament/deps.sh --shaders "$out/Assets/$1"; fi
}

samples=(cubes cabin)
gems=(template world_streaming flecs assimp)
if [[ "$sdl" == yes ]]; then gems+=(SDL_base SDL_platform SDL_textures); fi
if [[ "$filament" == yes ]]; then gems+=(filament); fi

if [[ ${#named[@]} -gt 0 ]]; then
    # Just the ones named: the way to rebuild a gem while the app runs.
    samples=()
    gems=()
    for name in "${named[@]}"; do
        if [[ -d "samples/$name" ]]; then samples+=("$name"); else gems+=("$name"); fi
    done
else
    check_layout
    # A full build starts from empty folders, so that no file of an older build stays in them.
    rm -rf "$out" "$obj"
    mkdir -p "$out" "$obj"
    # An older build.sh wrote to other places in build/. Delete all but the folders of a configuration.
    find build -mindepth 1 -maxdepth 1 ! -name bin ! -name obj -exec rm -rf {} +
    find build/bin build/obj -mindepth 1 -maxdepth 1 \
        ! -name '*-clang-*-debug' ! -name '*-clang-*-optimized' ! -name '*-clang-*-release' -exec rm -rf {} +
    build_target magic-qa "$out" ${app_args[@]+"${app_args[@]}"}
    # The unit tests need nothing built and nothing on disk. They run with the checks of the compiler on.
    "$C3C" test magic-tests --output-dir "$obj" --build-dir "$obj"
fi
mkdir -p "$out/Gems" "$obj"
for sample in ${samples[@]+"${samples[@]}"}; do build_sample "$sample"; done
for gem in ${gems[@]+"${gems[@]}"}; do
    # A gem gets its own third-party libraries. The deps.sh of its folder puts what the app loads in out,
    # and prints the c3c arguments that link to the libraries.
    # The folder of a target has the name of the target, or the target `<folder>_<part>` is in `src/gems/<folder>`.
    deps_args=()
    deps_script="src/gems/$gem/deps.sh"
    if [[ ! -f "$deps_script" ]]; then deps_script="src/gems/${gem%%_*}/deps.sh"; fi
    if [[ -f "$deps_script" ]]; then
        deps_output="$(bash "$deps_script" "$out")"
        while IFS= read -r arg; do [[ -n "$arg" ]] && deps_args+=("$arg"); done <<< "$deps_output"
    fi
    build_target "$gem" "$out/Gems" ${gem_args[@]+"${gem_args[@]}"} ${deps_args[@]+"${deps_args[@]}"}
done

echo
echo "Run it:  cd $out && ./cubes, ./cabin or ./magic-qa"
