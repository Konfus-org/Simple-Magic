#!/usr/bin/env bash
# Gets Filament for the filament gem, builds it with the wrapper of the gem and puts the library in deps/filament.
# Prints the c3c arguments that link to it, one on each line. build.sh runs this script before it builds the gem,
# and gives it the folder of the app. The library goes into that folder. The one for a `release` has no shader
# compiler. The default configuration is `debug`.
#
#   deps.sh [folder of the app] [configuration]
#   deps.sh --shaders <folder>    # only compile each shader in the folder, in its place
#   deps.sh --texts <folder>      # the same, but a shader that changed stays a text, for a running app to compile
set -euo pipefail
cd "$(dirname "$0")/../../.."

# The last version for Linux with no WebGPU, which adds 50 MB and needs libX11 to load. 1.82.0 also does not run on
# Ubuntu 24.04: its material compiler needs glibc 2.43.
FILAMENT_VERSION=1.77.0
source_dir=src/gems/filament
dir=deps/filament
package=deps/filament/package
tmp=deps/filament.tmp

# A library comes before the ones that it uses, as the linker of Linux needs.
compiler_libs=(matp filamat shaders)
libs=(filament backend bluegl bluevk filabridge filaflat geometry smol-v zstd utils abseil)

# What is different on each system: the package, the folders around its files, the folder of its libraries, their
# names, and the graphics libraries that the materials are for.
system="$(uname -s)-$(uname -m)"
case "$system" in
    Linux-x86_64) name=linux strip=1 lib_dir=lib/x86_64 lib_form=lib%s.a apis=(-a opengl -a vulkan) ;;
    Darwin-arm64) name=mac strip=1 lib_dir=lib/arm64 lib_form=lib%s.a apis=(-a opengl -a metal -a vulkan) ;;
    MINGW*-x86_64 | MSYS*-x86_64) name=windows strip=0 lib_dir=lib/x86_64/mt lib_form=%s.lib apis=(-a opengl -a vulkan) ;;
    *)
        echo "Filament has no package for $system. To build with no renderer, run ./build.sh --no-filament." >&2
        exit 1
        ;;
esac
matc=bin/matc
if [[ "$name" == windows ]]; then matc=bin/matc.exe; fi

# Apart from the wrapper, so that a change of the wrapper does not get the package again: it is 850 MB for Windows.
# For the same reason all of it stays here, also what the gem does not use yet.
# The version file is the last thing written, so a download that stopped part way starts again.
package_version="all of $FILAMENT_VERSION"
if [[ "$(cat "$package/version" 2>/dev/null || true)" != "$package_version" ]]; then
    echo "Getting Filament $FILAMENT_VERSION into $package" >&2
    rm -rf "$package"
    mkdir -p "$package"
    base="https://github.com/google/filament/releases/download/v$FILAMENT_VERSION"
    # As root, tar gives each file its owner on the build machine of Filament, and a container can refuse that.
    curl -fsSL "$base/filament-v$FILAMENT_VERSION-$name.tgz" |
        tar -xz --no-same-owner -C "$package" --strip-components="$strip"
    echo "$package_version" > "$package/version"
fi

# What `matc` needs for each shader. The UV 0, 0 of Magic is the top left corner, and so is the first pixel of a texture.
# The renderer uses none of the variants of the filter.
matc_args=(-p desktop "${apis[@]}" -PflipUV=false -V skinning,vsm,ssr,stereo)

# Builds the tool that makes the input of `matc` from a shader, unless nothing that it is made of changed.
tool="$dir/tool/glsl_to_mat"
build_tool() {
    local c3c version
    c3c="$(bash tools/c3c.sh)"
    version="$c3c $(cat deps/c3c/version 2>/dev/null || true) \
        $(find project.json src/core tools/glsl_to_mat "$source_dir/shaders" -type f -exec cat {} + | cksum)"
    [[ "$(cat "$dir/tool/version" 2>/dev/null || true)" == "$version" ]] && return 0
    echo "Building glsl_to_mat" >&2
    rm -rf "$dir/tool"
    mkdir -p "$dir/tool"
    "$c3c" build glsl_to_mat --output-dir "$dir/tool" --build-dir "$dir/tool" --no-headers -O1 >&2
    echo "$version" > "$dir/tool/version"
}

if [[ "${1:-}" == --shaders || "${1:-}" == --texts ]]; then
    build_tool
    # The app loads only a file that changed, and the mistake of a shader can be in a file that it includes. So a text
    # gets a last line that is new after a change of what it is made of.
    texts="$(find "$2" -type f -name '*.glsl' -exec cat {} + | git hash-object --stdin)"
    # A shader takes a second or more, so the ones that did not change come from the last time.
    mkdir -p "$dir/shaders"
    # Only one with a `.meta` file is a shader: the others are for `#include`.
    find "$2" -type f -name '*.glsl' | while IFS= read -r shader; do
        [[ -f "$shader.meta" ]] || continue
        # Before a shader is compiled in its place, because it can also be one that a different shader includes.
        if ! "$tool" "$shader" "$shader.mat" >&2; then
            # The app says it too, where the person looks.
            [[ "$1" == --texts ]] || exit 1
            rm -f "$shader.mat"
            printf '\n// %s\n' "$texts" >> "$shader"
        fi
    done
    find "$2" -type f -name '*.glsl.mat' | while IFS= read -r material; do
        shader="${material%.mat}"
        key="$({ echo "$FILAMENT_VERSION ${matc_args[*]}"; cat "$material"; } | git hash-object --stdin)"
        compiled="$dir/shaders/$key"
        if [[ ! -f "$compiled" && "$1" == --texts ]]; then
            printf '\n// %s\n' "$key" >> "$shader"
            rm "$material"
            continue
        fi
        if [[ ! -f "$compiled" ]]; then
            echo "Compiling $shader" >&2
            if ! "$package/$matc" "${matc_args[@]}" -o "$compiled.tmp" "$material" >&2; then
                # An error has the number of the file: 0 is the shader.
                sed -n 's|^// File|File|p' "$material" >&2
                echo "$shader does not compile." >&2
                exit 1
            fi
            mv "$compiled.tmp" "$compiled"
        fi
        rm "$material"
        cp "$compiled" "$shader"
    done
    exit 0
fi

out="${1:-}"
# A released app has only compiled shaders, and the compiler is larger than the rest of the library.
lib_out="$dir/lib-release"
has_compiler=OFF
if [[ "${2:-debug}" != release ]]; then
    lib_out="$dir/lib"
    has_compiler=ON
    libs=("${compiler_libs[@]}" "${libs[@]}")
fi

# A change of the wrapper or of what makes its materials builds the library again, as a new version of Filament does.
resources=src/core/resources
version="$FILAMENT_VERSION $has_compiler $(cat "$source_dir"/{wrapper.cpp,compiler.cpp,layer.mm,CMakeLists.txt} "$source_dir"/shaders/* "$resources"/* | cksum) ${matc_args[*]}"
if [[ "$(cat "$lib_out/version" 2>/dev/null || true)" != "$version" ]]; then
    echo "Building the wrapper of Filament" >&2
    rm -rf "${lib_out:?}" "$tmp"
    mkdir -p "$tmp" "$lib_out"
    build_tool
    for look in opaque transparent placeholder; do
        "$tool" "$resources/$look.glsl" "$tmp/$look.mat" >&2
        "$package/$matc" "${matc_args[@]}" -f header -o "$tmp/$look.inc" "$tmp/$look.mat" >&2
    done
    paths=
    for lib in "${libs[@]}"; do
        # shellcheck disable=SC2059
        paths+="$lib_dir/$(printf "$lib_form" "$lib");"
    done
    # Filament is made with clang and its C++ library, and the default compiler of Linux has a different one.
    if [[ "$name" == linux ]]; then export CXX="${CXX:-clang++}"; fi
    cmake --no-warn-unused-cli -S "$source_dir" -B "$tmp/build" -DCMAKE_BUILD_TYPE=Release \
        -DFILAMENT_DIR="$PWD/$package" -DFILAMENT_LIBS="${paths%;}" -DMATERIAL_DIR="$PWD/$tmp" -DHAS_COMPILER="$has_compiler" >&2
    cmake --build "$tmp/build" --config Release --parallel >&2
    # Visual Studio puts the files in a folder for the configuration.
    find "$tmp/build" -type f \
        \( -name filament_c.dll -o -name filament_c.lib -o -name libfilament_c.so -o -name libfilament_c.dylib \) \
        -exec cp {} "$lib_out/" \;
    rm -rf "$tmp"
    echo "$version" > "$lib_out/version"
fi

# Copies the library into the folder of the app, unless the same file is there.
# An app that runs holds the file, so a copy over it fails and stops the hot reload of a gem.
copy_to_app() {
    [[ -n "$out" ]] || return 0
    mkdir -p "$out"
    cmp -s "$lib_out/$1" "$out/$1" || cp "$lib_out/$1" "$out/"
}

printf '%s\n' -L "$lib_out"
# A gem is in the Gems folder of the app, so it looks for the library one folder up.
case "$name" in
    linux)
        copy_to_app libfilament_c.so
        printf '%s\n' -z '-rpath=$ORIGIN/..'
        ;;
    mac)
        copy_to_app libfilament_c.dylib
        printf '%s\n' -z -rpath -z @loader_path/..
        ;;
    *)
        copy_to_app filament_c.dll
        ;;
esac
