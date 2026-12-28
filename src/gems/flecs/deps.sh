#!/usr/bin/env bash
# Gets flecs for the flecs gem, builds it with the wrapper of the gem and puts the library in deps/flecs.
# Prints the c3c arguments that link to it, one on each line. build.sh runs this script before it builds the gem,
# and gives it the folder of the app. The library goes into that folder.
#
#   deps.sh [folder of the app]
set -euo pipefail
cd "$(dirname "$0")/../../.."

FLECS_VERSION=4.2.0
source_dir=src/gems/flecs
dir=deps/flecs
tmp=deps/flecs.tmp

# A change of the wrapper builds the library again, as a new version of flecs does.
version="$FLECS_VERSION $(cat "$source_dir/wrapper.c" "$source_dir/CMakeLists.txt" | cksum)"

# The version file is the last thing written, so a build that stopped part way starts again.
if [[ "$(cat "$dir/version" 2>/dev/null || true)" != "$version" ]]; then
    echo "Getting flecs $FLECS_VERSION into $dir" >&2
    base="https://raw.githubusercontent.com/SanderMertens/flecs/v$FLECS_VERSION/distr"
    rm -rf "$dir" "$tmp"
    mkdir -p "$tmp" "$dir/lib"
    curl -fsSL -o "$tmp/flecs.h" "$base/flecs.h"
    curl -fsSL -o "$tmp/flecs.c" "$base/flecs.c"
    cmake --no-warn-unused-cli -S "$source_dir" -B "$tmp/build" -DCMAKE_BUILD_TYPE=Release -DFLECS_DIR="$PWD/$tmp" >&2
    cmake --build "$tmp/build" --config Release --parallel >&2
    # Visual Studio puts the files in a folder for the configuration.
    find "$tmp/build" -type f \
        \( -name flecs_c.dll -o -name flecs_c.lib -o -name libflecs_c.so -o -name libflecs_c.dylib \) \
        -exec cp {} "$dir/lib/" \;
    rm -rf "$tmp"
    echo "$version" > "$dir/version"
fi

# Copies the library into the folder of the app, unless the same file is there.
# An app that runs holds the file, so a copy over it fails and stops the hot reload of a gem.
copy_to_app() {
    [[ -n "$out" ]] || return 0
    mkdir -p "$out"
    cmp -s "$dir/lib/$1" "$out/$1" || cp "$dir/lib/$1" "$out/"
}

out="${1:-}"
printf '%s\n' -L "$dir/lib"
# A gem is in the Gems folder of the app, so it looks for the library one folder up.
case "$(uname -s)" in
    Linux)
        copy_to_app libflecs_c.so
        printf '%s\n' -z '-rpath=$ORIGIN/..'
        ;;
    Darwin)
        copy_to_app libflecs_c.dylib
        printf '%s\n' -z -rpath -z @loader_path/..
        ;;
    *)
        copy_to_app flecs_c.dll
        ;;
esac
