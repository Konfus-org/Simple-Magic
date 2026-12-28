#!/usr/bin/env bash
# Gets SDL 3 for the SDL gems and puts it in deps/SDL3. Prints the c3c arguments that link to it, one on each line.
# build.sh runs this script before it builds an SDL gem.
#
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
            cp "$tmp/SDL3-$SDL_VERSION/lib/x64/"* "$dir/lib/"
            ;;
    esac
    rm -rf "$tmp"
    echo "$SDL_VERSION" > "$dir/version"
fi

printf '%s\n' -L "$dir/lib"
