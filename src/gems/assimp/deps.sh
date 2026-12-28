#!/usr/bin/env bash
# Gets Assimp for the assimp gem, builds it with the wrapper of the gem and puts the library in deps/assimp.
# Prints the c3c arguments that link to it, one on each line. build.sh runs this script before it builds the gem,
# and gives it the folder of the app. The library goes into that folder.
#
#   deps.sh [folder of the app]
set -euo pipefail
cd "$(dirname "$0")/../../.."

ASSIMP_VERSION=6.0.6
source_dir=src/gems/assimp
dir=deps/assimp
tmp=deps/assimp.tmp

# A change of the wrapper builds the library again, as a new version of Assimp does.
version="$ASSIMP_VERSION $(cat "$source_dir/wrapper.c" "$source_dir/CMakeLists.txt" | cksum)"

# The version file is the last thing written, so a build that stopped part way starts again.
if [[ "$(cat "$dir/version" 2>/dev/null || true)" != "$version" ]]; then
    echo "Getting Assimp $ASSIMP_VERSION into $dir" >&2
    rm -rf "$dir" "$tmp"
    mkdir -p "$tmp/source" "$dir/lib"
    # The test models are most of the archive. Without them the script also writes no path that is too long for Windows.
    curl -fsSL "https://github.com/assimp/assimp/archive/refs/tags/v$ASSIMP_VERSION.tar.gz" |
        tar -xz -C "$tmp/source" --strip-components=1 --exclude='*/test/*'
    cmake --no-warn-unused-cli -S "$source_dir" -B "$tmp/build" \
        -DCMAKE_BUILD_TYPE=Release -DASSIMP_DIR="$PWD/$tmp/source" >&2
    cmake --build "$tmp/build" --config Release --target assimp_c --parallel >&2
    # Visual Studio puts the files in a folder for the configuration.
    find "$tmp/build" -type f \
        \( -name assimp_c.dll -o -name assimp_c.lib -o -name libassimp_c.so -o -name libassimp_c.dylib \) \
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
        copy_to_app libassimp_c.so
        printf '%s\n' -z '-rpath=$ORIGIN/..'
        ;;
    Darwin)
        copy_to_app libassimp_c.dylib
        printf '%s\n' -z -rpath -z @loader_path/..
        ;;
    *)
        copy_to_app assimp_c.dll
        ;;
esac
