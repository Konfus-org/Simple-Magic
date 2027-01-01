#!/usr/bin/env bash
# Gets meshoptimizer for the meshopt gem, builds it and puts the library in deps/meshopt.
# Prints the c3c arguments that link to it, one on each line. build.sh runs this script before it builds the gem,
# and gives it the folder of the app. The library goes into that folder.
#
#   deps.sh [folder of the app]
set -euo pipefail
cd "$(dirname "$0")/../../.."

MESHOPT_VERSION=1.3
dir=deps/meshopt
tmp=deps/meshopt.tmp

# The version file is the last thing written, so a build that stopped part way starts again.
if [[ "$(cat "$dir/version" 2>/dev/null || true)" != "$MESHOPT_VERSION" ]]; then
    echo "Getting meshoptimizer $MESHOPT_VERSION into $dir" >&2
    rm -rf "$dir" "$tmp"
    mkdir -p "$tmp/source" "$dir/lib"
    # Only the library: the demo has files of its own that the build does not need.
    curl -fsSL "https://github.com/zeux/meshoptimizer/archive/refs/tags/v$MESHOPT_VERSION.tar.gz" |
        tar -xz -C "$tmp/source" --strip-components=1 --exclude='*/demo/*'
    # The C runtime goes into the library, so that the app needs no debug runtime of Visual Studio.
    cmake --no-warn-unused-cli -S "$tmp/source" -B "$tmp/build" -DCMAKE_BUILD_TYPE=Release \
        -DMESHOPT_BUILD_SHARED_LIBS=ON -DCMAKE_POLICY_DEFAULT_CMP0091=NEW \
        -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded >&2
    cmake --build "$tmp/build" --config Release --target meshoptimizer --parallel >&2
    # Visual Studio puts the files in a folder for the configuration. On Linux the .so can be a link.
    find "$tmp/build" \( -name meshoptimizer.dll -o -name meshoptimizer.lib -o -name 'libmeshoptimizer.so' \
        -o -name libmeshoptimizer.dylib \) -exec cp -L {} "$dir/lib/" \;
    rm -rf "$tmp"
    echo "$MESHOPT_VERSION" > "$dir/version"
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
        copy_to_app libmeshoptimizer.so
        printf '%s\n' -z '-rpath=$ORIGIN/..'
        ;;
    Darwin)
        copy_to_app libmeshoptimizer.dylib
        printf '%s\n' -z -rpath -z @loader_path/..
        ;;
    *)
        copy_to_app meshoptimizer.dll
        ;;
esac
