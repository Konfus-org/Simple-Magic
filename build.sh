#!/usr/bin/env bash
# Builds the engine's QA app, the samples and every gem into build/bin/<system>-clang-<processor>-<configuration>,
# such as build/bin/win-clang-x64-debug, and runs the unit tests. The folder of a release has no QA app, and can go into
# a zip as it is.
# Gets what the build needs and puts it in deps/: c3c, and what each gem names in the deps.sh of its folder.
#
#   ./build.sh --optimized                      # or --release; --debug is the default
#   ./build.sh --no-sdl                         # skip the SDL gems
#   ./build.sh --no-filament                    # skip the renderer, whose package for Windows is 850 MB
#   ./build.sh template cubes                   # rebuild just those gems and samples
#   C3C=/path/to/c3c ./build.sh                 # use that c3c, and do not get one
set -euo pipefail
cd "$(dirname "$0")"

C3C="$(bash tools/c3c.sh)"
export C3C # For each deps.sh.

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
options=() # Each argument but the configuration.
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
    case "$arg" in --debug | --optimized | --release) ;; *) options+=("$arg") ;; esac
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
# out of a release holds only what a person needs to run the app, so the folder can go into a zip as it is.
# obj holds each other file of the build: the unit tests, the object files, and the .pdb and .lib files of Windows.
platform="$os-clang-$arch"
out="build/bin/$platform-$config"
obj="build/obj/$platform-$config"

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

# Builds one gem into the Gems folder of $out. <gem>
build_gem() {
    # A gem gets its own third-party libraries. The deps.sh of its folder puts what the app loads in out,
    # and prints the c3c arguments that link to the libraries.
    # The folder of a target has the name of the target, or the target `<folder>_<part>` is in `src/gems/<folder>`.
    local deps_args=() deps_script="src/gems/$1/deps.sh" deps_output arg
    if [[ ! -f "$deps_script" ]]; then deps_script="src/gems/${1%%_*}/deps.sh"; fi
    if [[ -f "$deps_script" ]]; then
        deps_output="$(bash "$deps_script" "$out" "$config")"
        while IFS= read -r arg; do [[ -n "$arg" ]] && deps_args+=("$arg"); done <<< "$deps_output"
    fi
    build_target "$1" "$out/Gems" ${gem_args[@]+"${gem_args[@]}"} ${deps_args[@]+"${deps_args[@]}"}
}

# Bakes the assets of one sample into its cache in deps/, so that a mistake in an asset stops the build. An app that is
# not a release reads the files of `samples/` itself, and bakes the ones that change.
# <sample> [folder for the baked files]
bake_assets() {
    # With no renderer, nothing compiles a shader.
    if [[ "$filament" == no ]]; then return 0; fi
    local app="build/bin/$platform-${config/release/optimized}" gem missing=""
    for gem in filament assimp meshopt; do
        if [[ -z "$(find "$app/Gems" -name "*$gem*")" ]]; then missing+=" $gem"; fi
    done
    if [[ -n "$missing" ]]; then
        echo "The assets of '$1' need more gems to bake. Add these to the names after ./build.sh:$missing" >&2
        exit 1
    fi
    # Without Git LFS, git writes a few lines of text in the place of each large file, and no loader can read them.
    if [[ -n "$(find "samples/$1/Assets" -type f -size -2 -exec grep -l '^version https://git-lfs' {} +)" ]]; then
        echo "The assets of '$1' do not bake, because they need Git LFS. Run 'git lfs pull' to get them." >&2
        if [[ "$config" == release ]]; then exit 1; fi
        return 0
    fi
    # There is no window, so a machine with no screen can bake.
    (cd "$app" && SDL_VIDEODRIVER=dummy "./$1" --bake ${2+"$2"})
}

# Builds one sample beside the QA app, so that it uses the same gems, which it needs to bake its assets. <sample>
build_sample() {
    build_target "$1" "$out" ${app_args[@]+"${app_args[@]}"}
    if [[ "$config" != release ]]; then
        bake_assets "$1"
        return 0
    fi
    # First without the assets of an older build, because one that has a new name would be there two times.
    rm -rf "${out:?}/Assets/$1"
    mkdir -p "$out/Assets/$1"
    cp -R "samples/$1/Assets/." "$out/Assets/$1/"
    bake_assets "$1" "../$platform-release/Assets/$1"
}

# Runs each sample of a release from a copy of its folder, as a person who got it does. The log files thus go to the
# copy, and not into the release. <sample>...
check_release() {
    local copy="$obj/check" sample
    rm -rf "${copy:?}"
    cp -R "$out" "$copy"
    rm -rf "${copy:?}/logs"
    for sample in "$@"; do
        echo "Running the release of $sample"
        (cd "$copy" && SDL_VIDEODRIVER=dummy "./$sample" --headless --frames 120)
        if [[ -z "$(find "$copy/logs" -name "*.log" -size +0)" ]] || grep -h "\[ERROR\]" "$copy"/logs/*.log >&2; then
            echo "The release of $sample has errors or wrote no log." >&2
            exit 1
        fi
        rm -rf "${copy:?}/logs" # So that the next sample must write its own.
    done
    rm -rf "${copy:?}"
}

samples=(cubes cabin)
gems=(template world_streaming flecs assimp)
if [[ "$sdl" == yes ]]; then gems+=(SDL_base SDL_platform SDL_textures); fi
if [[ "$filament" == yes ]]; then gems+=(filament); fi
# It only bakes, and a release has its models baked. The optimized build that a release does first has it.
if [[ "$config" != release ]]; then gems+=(meshopt); fi

if [[ ${#named[@]} -gt 0 ]]; then
    # Just the ones named: the way to rebuild a gem while the app runs.
    samples=()
    gems=()
    for name in "${named[@]}"; do
        if [[ -d "samples/$name" ]]; then
            samples+=("$name")
        elif [[ "$config" != release || "$name" != meshopt ]]; then
            gems+=("$name")
        fi
    done
fi

# A release cannot bake, so the same optimized samples and gems bake its assets. Also for a gem alone, so that the next
# sample does not get what the old one baked.
if [[ "$config" == release && "$filament" == yes ]]; then
    ./build.sh --optimized ${options[@]+"${options[@]}"}
fi

if [[ ${#named[@]} -eq 0 ]]; then
    check_layout
    # A full build starts from empty folders, so that no file of an older build stays in them.
    rm -rf "$out" "$obj"
    mkdir -p "$out" "$obj"
    # An older build.sh wrote to other places in build/. Delete all but the folders of a configuration.
    find build -mindepth 1 -maxdepth 1 ! -name bin ! -name obj -exec rm -rf {} +
    find build/bin build/obj -mindepth 1 -maxdepth 1 \
        ! -name '*-clang-*-debug' ! -name '*-clang-*-optimized' ! -name '*-clang-*-release' -exec rm -rf {} +
    # Not in a release, whose folder a person gets as it is.
    if [[ "$config" != release ]]; then build_target magic-qa "$out"; fi
    # The unit tests need nothing built and nothing on disk. They run with the checks of the compiler on.
    "$C3C" test magic-tests --output-dir "$obj" --build-dir "$obj"
fi
mkdir -p "$out/Gems" "$obj"
for gem in ${gems[@]+"${gems[@]}"}; do build_gem "$gem"; done
for sample in ${samples[@]+"${samples[@]}"}; do build_sample "$sample"; done

echo
if [[ "$config" == release ]]; then
    # With a part of the gems, a sample has errors that say so.
    if [[ ${#named[@]} -eq 0 && "$sdl" == yes && "$filament" == yes ]]; then check_release "${samples[@]}"; fi
    echo "The release is in $out. Put the folder in a zip."
else
    echo "Run it:  cd $out && ./cubes, ./cabin or ./magic-qa"
fi
