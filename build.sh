#!/usr/bin/env bash
# Builds the engine's QA app, the samples and every gem into build/bin/<system>-clang-<processor>-<configuration>,
# such as build/bin/win-clang-x64-debug, and runs the unit tests. That folder holds only what the app needs to run.
# Gets what the build needs and puts it in deps/: c3c, and what each gem names in the deps.sh of its folder.
#
#   ./build.sh --optimized                      # or --release; --debug is the default
#   ./build.sh --no-sdl                         # skip the SDL gems
#   ./build.sh --no-filament                    # skip the renderer, whose package for Windows is 850 MB
#   ./build.sh template cubes                   # rebuild just those gems and samples
#   ./build.sh --assets cubes                   # give a running sample its changed assets, and build no code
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

# The arguments: a configuration, --no-sdl, --no-filament, --assets, or the names of gems and samples.
config=debug
only_assets=no
sdl=yes
filament=yes
named=()
for arg in "$@"; do
    case "$arg" in
        --debug | --optimized | --release) config="${arg#--}" ;;
        --no-sdl) sdl=no ;;
        --no-filament) filament=no ;;
        --assets) only_assets=yes ;;
        -*)
            echo "Unknown option '$arg'." \
                "The options are --debug, --optimized, --release, --no-sdl, --no-filament and --assets." >&2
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

# Builds one target that can bake, and keeps the version of what it is made of. The cache of the assets needs the
# version of the library that bakes, and the sources can be newer. <target> <folder of it> <function> [argument]...
keep_version() {
    local target="$1" version
    # Before the build, so that a source that changes during it gives a new version the next time.
    version="$(find "$2" src/core/assets/bake.c3 src/core/assets/shader.c3 -type f ! -path '*/Assets/*' \
        -exec cksum {} + | LC_ALL=C sort | cksum)"
    rm -f "$obj/$target.version"
    "${@:3}"
    echo "$version" > "$obj/$target.version"
}

# Builds one gem into the Gems folder of $out. <gem>
build_gem() {
    # The folder of a target has the name of the target, or the target `<folder>_<part>` is in `src/gems/<folder>`.
    local folder="src/gems/$1"
    if [[ ! -d "$folder" ]]; then folder="src/gems/${1%%_*}"; fi
    if [[ ! -d "$folder" ]]; then echo "There is no gem or sample '$1'." >&2; exit 1; fi
    keep_version "$1" "$folder" build_gem_library "$1" "$folder"
}

# Builds the library of one gem and what it loads. <gem> <folder of the gem>
build_gem_library() {
    # A gem gets its own third-party libraries. The deps.sh of its folder puts what the app loads in out,
    # and prints the c3c arguments that link to the libraries.
    local deps_args=() deps_output arg
    if [[ -f "$2/deps.sh" ]]; then
        deps_output="$(bash "$2/deps.sh" "$out" "$config")"
        while IFS= read -r arg; do [[ -n "$arg" ]] && deps_args+=("$arg"); done <<< "$deps_output"
    fi
    build_target "$1" "$out/Gems" ${gem_args[@]+"${gem_args[@]}"} ${deps_args[@]+"${deps_args[@]}"}
}

# The gems whose loaders have a `bake`. A change of one of them bakes each asset again.
baking_gems=()
if [[ "$filament" == yes ]]; then baking_gems+=(filament); fi

# Runs a build function for the copy of the app that bakes the assets of a release, because a release cannot bake.
# That copy is no part of the release. <function> [argument]...
for_baker() {
    if [[ "$config" != release ]]; then return 0; fi
    local out="$obj/baker" config=optimized config_args=(-O1) app_args=()
    local obj="$out/obj"
    mkdir -p "$out/Gems" "$obj"
    "$@"
}

# Bakes the assets of one sample in a folder, in their place, with the option `--bake` of the sample. With a file for
# the list, an asset that changed stays as it is, for a running app to bake. <sample> <folder> [file for the list]
bake_assets() {
    if [[ ${#baking_gems[@]} -eq 0 ]]; then return 0; fi
    local app="$out" built="$obj" target version=""
    if [[ "$config" == release ]]; then app="$obj/baker" built="$obj/baker/obj"; fi
    for target in "${baking_gems[@]}" "$1"; do
        if [[ ! -f "$built/$target.version" ]]; then
            echo "The assets of '$1' need '$target' to bake. Build it first: ./build.sh --$config ${baking_gems[*]} $1" >&2
            exit 1
        fi
        version+="$(< "$built/$target.version") "
    done
    # The log file goes to obj, because out holds only what a person needs to run the app. There is no window, so a
    # machine with no screen can bake.
    SDL_VIDEODRIVER=dummy "$app/$1" --dirs "$obj" "$app/Gems" "$2" --bake "deps/baked/$1" "$version" ${3+"$3"}
}

# Copies the assets of one sample to a folder, and bakes the copy. <sample> <folder> [file for the list]
copy_assets() {
    # First without the assets of an older build, because one that has a new name would be there two times.
    rm -rf "${2:?}"
    mkdir -p "$2"
    cp -R "samples/$1/Assets/." "$2/"
    bake_assets "$1" "$2" ${3+"$3"}
}

# Builds one sample beside the QA app, so that it uses the same gems, which it needs to bake its assets. <sample>
build_sample() {
    for_baker keep_version "$1" "samples/$1" build_target "$1" "$obj/baker"
    keep_version "$1" "samples/$1" build_target "$1" "$out" ${app_args[@]+"${app_args[@]}"}
    copy_assets "$1" "$out/Assets/$1"
}

# Gives the sample in $out only the assets that changed, because a running app loads each file again that is new.
# <sample>
update_assets() {
    local from="$obj/Assets/$1" to="$out/Assets/$1" changes="$obj/$1.changes" list="$obj/$1.list" kind path turn
    # In a different folder, so that the app does not read an asset before it is baked.
    if [[ "$config" == release ]]; then
        copy_assets "$1" "$from"
    else
        # An app that is not a release bakes what changed, and shows what is wrong with it.
        rm -f "$list.new"
        copy_assets "$1" "$from" "$list.new"
    fi
    # Git and not `diff`, whose text is not safe to read if a name has a space. It gives 1 if there is a difference.
    # With no repository, whose attributes make a file with different line ends count as equal.
    GIT_DIR=/nonexistent git -c core.autocrlf=false diff --no-index --no-ext-diff --no-renames --name-status -z \
        "$to" "$from" > "$changes" || [[ $? -eq 1 ]]
    # An asset is also a change if only a file that it includes changed: its line in the list is then a new one.
    if [[ -f "$list.new" ]]; then
        touch "$list"
        while IFS= read -r path; do
            path="${path#* }"
            if cmp -s "$from/$path" "$to/$path"; then printf 'M\0%s\0' "$to/$path" >> "$changes"; fi
        done < <(grep -vxFf "$list" "$list.new" || true)
    fi
    # First the files that are gone, because a file with a new name can have the id only after the old one is gone.
    while IFS= read -r -d '' kind && IFS= read -r -d '' path; do
        if [[ "$kind" != D ]]; then continue; fi
        path="${path#"$to/"}"
        echo "Gone: $path"
        rm -f "${to:?}/$path"
    done < "$changes"
    # A folder can have the name of a new file.
    find "$to" -mindepth 1 -type d -empty -delete
    # The assets last, because one that the app bakes needs the new text of the files that it includes.
    for turn in others assets; do
        while IFS= read -r -d '' kind && IFS= read -r -d '' path; do
            if [[ "$kind" == D ]]; then continue; fi
            path="${path#"$to/"}"
            path="${path#"$from/"}"
            if [[ -f "$from/$path.meta" ]]; then
                if [[ "$turn" == others ]]; then continue; fi
            elif [[ "$turn" == assets ]]; then
                continue
            fi
            if [[ "$kind" == A ]]; then echo "New: $path"; else echo "Changed: $path"; fi
            mkdir -p "$(dirname "$to/$path")"
            cp "$from/$path" "$to/$path"
        done < "$changes"
    done
    # After the copies, so that the next run gives what a copy that failed did not.
    if [[ -f "$list.new" ]]; then mv "$list.new" "$list"; fi
}

samples=(cubes cabin)
gems=(template world_streaming flecs assimp)
if [[ "$sdl" == yes ]]; then gems+=(SDL_base SDL_platform SDL_textures); fi
if [[ "$filament" == yes ]]; then gems+=(filament); fi

if [[ "$only_assets" == yes ]]; then
    if [[ ${#named[@]} -eq 0 ]]; then echo "Name a sample: ./build.sh --assets cubes" >&2; exit 1; fi
    for name in "${named[@]}"; do
        if [[ ! -d "samples/$name/Assets" ]]; then echo "There is no sample '$name' with assets." >&2; exit 1; fi
        if [[ ! -d "$out/Assets/$name" ]]; then echo "Build the sample first: ./build.sh $name" >&2; exit 1; fi
        update_assets "$name"
    done
    exit 0
fi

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
for gem in ${gems[@]+"${gems[@]}"}; do
    build_gem "$gem"
    for_baker build_gem "$gem"
done
for sample in ${samples[@]+"${samples[@]}"}; do build_sample "$sample"; done

echo
echo "Run it:  cd $out && ./cubes, ./cabin or ./magic-qa"
