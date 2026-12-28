#!/usr/bin/env bash
# Gets SDL 3 for the SDL gems and puts it in deps/SDL3. Prints the c3c arguments that link to it, one on each line.
# build.sh runs this script before it builds an SDL gem, and gives it the folder of the app.
# The SDL library goes into that folder, so that the folder runs on a machine that has no SDL.
#
#   deps.sh [folder of the app]
#   SDL3_LIB_DIR=/path/to/sdl3/lib     # use an SDL 3 that is installed, and get nothing
#   SDL3_CMAKE_ARGS="-DSDL_X11=OFF"    # more arguments for the build of SDL on Linux and macOS
set -euo pipefail
cd "$(dirname "$0")/../../.."

SDL_VERSION=3.4.16
dir=deps/SDL3
tmp=deps/SDL3.tmp

if [[ -n "${SDL3_LIB_DIR:-}" ]]; then
    printf '%s\n' -L "$SDL3_LIB_DIR"
    exit 0
fi

# The version file is the last thing written, so a download that stopped part way starts again.
if [[ "$(cat "$dir/version" 2>/dev/null || true)" != "$SDL_VERSION" ]]; then
    echo "Getting SDL $SDL_VERSION into $dir" >&2
    base="https://github.com/libsdl-org/SDL/releases/download/release-$SDL_VERSION"
    rm -rf "$dir" "$tmp"
    mkdir -p "$tmp" "$dir/lib"
    case "$(uname -s)" in
        Linux | Darwin)
            # SDL has no prebuilt library for these systems, so build it from its source.
            curl -fsSL "$base/SDL3-$SDL_VERSION.tar.gz" | tar -xz -C "$tmp"
            # shellcheck disable=SC2086 # SDL3_CMAKE_ARGS holds more than one argument.
            cmake -S "$tmp/SDL3-$SDL_VERSION" -B "$tmp/build" -DCMAKE_BUILD_TYPE=Release \
                -DSDL_TESTS=OFF -DSDL_EXAMPLES=OFF \
                -DCMAKE_INSTALL_PREFIX="$PWD/$dir" -DCMAKE_INSTALL_LIBDIR=lib ${SDL3_CMAKE_ARGS:-} >&2
            cmake --build "$tmp/build" --parallel >&2
            cmake --install "$tmp/build" >&2
            ;;
        *)
            # Windows: the library that SDL builds for Visual C++.
            curl -fsSL -o "$tmp/sdl.zip" "$base/SDL3-devel-$SDL_VERSION-VC.zip"
            # Git Bash has no unzip on some machines. Windows has a tar that reads a zip.
            "$SYSTEMROOT/System32/tar.exe" -xf "$tmp/sdl.zip" -C "$tmp"
            cp "$tmp/SDL3-$SDL_VERSION/lib/x64/SDL3.lib" "$tmp/SDL3-$SDL_VERSION/lib/x64/SDL3.dll" "$dir/lib/"
            ;;
    esac
    rm -rf "$tmp"
    echo "$SDL_VERSION" > "$dir/version"
fi

# Copies the library into the folder of the app, unless the same file is there.
# An app that runs holds the file, so a copy over it fails and stops the hot reload of a gem.
copy_to_app() {
    [[ -n "$out" ]] || return 0
    mkdir -p "$out"
    cmp -s "$dir/lib/$1" "$out/$1" || cp -L "$dir/lib/$1" "$out/"
}

out="${1:-}"
printf '%s\n' -L "$dir/lib"
# A gem is in the Gems folder of the app, so it looks for the library one folder up.
case "$(uname -s)" in
    Linux)
        copy_to_app libSDL3.so.0
        printf '%s\n' -z '-rpath=$ORIGIN/..'
        ;;
    Darwin)
        copy_to_app libSDL3.0.dylib
        printf '%s\n' -z -rpath -z @loader_path/..
        ;;
    *)
        # Windows looks for a library in the folder of the app.
        copy_to_app SDL3.dll
        ;;
esac
