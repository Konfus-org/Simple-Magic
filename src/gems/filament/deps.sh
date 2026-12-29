#!/usr/bin/env bash
# Gets Filament for the filament gem, builds it with the wrapper of the gem and puts the library in deps/filament.
# Prints the c3c arguments that link to it, one on each line. build.sh runs this script before it builds the gem,
# and gives it the folder of the app. The library goes into that folder.
#
#   deps.sh [folder of the app]
#   deps.sh --shaders <folder>    # only compile each shader in the folder, in its place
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
libs=(filament backend bluegl bluevk filabridge filaflat geometry smol-v zstd utils abseil)

# What is different on each system: the package, the folder that it has around its files, the folder of its libraries,
# their names, and the graphics libraries that the materials are for.
system="$(uname -s)-$(uname -m)"
case "$system" in
    Linux-x86_64) name=linux top=filament/ lib_dir=lib/x86_64 lib_form=lib%s.a apis=(-a opengl -a vulkan) ;;
    Darwin-arm64) name=mac top=filament/ lib_dir=lib/arm64 lib_form=lib%s.a apis=(-a opengl -a metal -a vulkan) ;;
    MINGW*-x86_64 | MSYS*-x86_64) name=windows top= lib_dir=lib/x86_64/mt lib_form=%s.lib apis=(-a opengl -a vulkan) ;;
    *)
        echo "Filament has no package for $system. To build with no renderer, run ./build.sh --no-filament." >&2
        exit 1
        ;;
esac
matc=bin/matc
if [[ "$name" == windows ]]; then matc=bin/matc.exe; fi

# Apart from the wrapper, so that a change of the wrapper does not get the package again: it is 830 MB for Windows.
# The version file is the last thing written, so a download that stopped part way starts again.
if [[ "$(cat "$package/version" 2>/dev/null || true)" != "$FILAMENT_VERSION" ]]; then
    echo "Getting Filament $FILAMENT_VERSION into $package" >&2
    rm -rf "$package"
    mkdir -p "$package"
    # Only what the wrapper uses: the package also has tools, and each library in more than one form.
    files=("${top}include" "$top$matc" "${top}LICENSE")
    for lib in "${libs[@]}"; do
        # shellcheck disable=SC2059 # The form is not from outside.
        files+=("$top$lib_dir/$(printf "$lib_form" "$lib")")
    done
    strip=0
    if [[ -n "$top" ]]; then strip=1; fi
    base="https://github.com/google/filament/releases/download/v$FILAMENT_VERSION"
    # As root, tar gives each file its owner on the build machine of Filament, and a container can refuse that.
    curl -fsSL "$base/filament-v$FILAMENT_VERSION-$name.tgz" |
        tar -xz --no-same-owner -C "$package" --strip-components="$strip" "${files[@]}"
    echo "$FILAMENT_VERSION" > "$package/version"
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

if [[ "${1:-}" == --shaders ]]; then
    build_tool
    # A shader takes a second or more, so the ones that did not change come from the last time.
    mkdir -p "$dir/shaders"
    # Only one with a sidecar is a shader: the others are for `#include`.
    find "$2" -type f -name '*.glsl' | while IFS= read -r shader; do
        [[ -f "$shader.meta" ]] || continue
        # Before a shader is compiled in its place, because it can also be one that a different shader includes.
        "$tool" "$shader" "$shader.mat" >&2
    done
    find "$2" -type f -name '*.glsl.mat' | while IFS= read -r material; do
        shader="${material%.mat}"
        key="$({ echo "$FILAMENT_VERSION ${matc_args[*]}"; cat "$material"; } | git hash-object --stdin)"
        compiled="$dir/shaders/$key"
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

# A change of the wrapper builds the library again, as a new version of Filament does.
version="$FILAMENT_VERSION $(cat "$source_dir"/{wrapper.cpp,layer.mm,surface.mat,CMakeLists.txt} | cksum) ${matc_args[*]}"
if [[ "$(cat "$dir/version" 2>/dev/null || true)" != "$version" ]]; then
    echo "Building the wrapper of Filament" >&2
    rm -rf "${dir:?}/lib" "$dir/version" "$tmp"
    mkdir -p "$tmp" "$dir/lib"
    # `masked` cuts out the parts that a texture leaves empty, such as the ones between leaves.
    "$package/$matc" "${matc_args[@]}" -f header -TBLENDING=masked -o "$tmp/opaque.inc" "$source_dir/surface.mat"
    "$package/$matc" "${matc_args[@]}" -f header -TBLENDING=fade -o "$tmp/transparent.inc" "$source_dir/surface.mat"
    paths=
    for lib in "${libs[@]}"; do
        # shellcheck disable=SC2059
        paths+="$lib_dir/$(printf "$lib_form" "$lib");"
    done
    # Filament is made with clang and its C++ library, and the default compiler of Linux has a different one.
    if [[ "$name" == linux ]]; then export CXX="${CXX:-clang++}"; fi
    cmake --no-warn-unused-cli -S "$source_dir" -B "$tmp/build" -DCMAKE_BUILD_TYPE=Release \
        -DFILAMENT_DIR="$PWD/$package" -DFILAMENT_LIBS="${paths%;}" -DMATERIAL_DIR="$PWD/$tmp" >&2
    cmake --build "$tmp/build" --config Release --parallel >&2
    # Visual Studio puts the files in a folder for the configuration.
    find "$tmp/build" -type f \
        \( -name filament_c.dll -o -name filament_c.lib -o -name libfilament_c.so -o -name libfilament_c.dylib \) \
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
