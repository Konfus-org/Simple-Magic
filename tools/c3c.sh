#!/usr/bin/env bash
# Gets the pinned c3c, puts it in deps/c3c unless it is there, and prints its path. With C3C set, it prints that one.
set -euo pipefail
cd "$(dirname "$0")/.."

C3C_VERSION=0.8.7

if [[ -n "${C3C:-}" ]]; then
    echo "$C3C"
    exit 0
fi

dir=deps/c3c tmp=deps/c3c.tmp base="https://github.com/c3lang/c3c/releases/download/v$C3C_VERSION"
if [[ "$(cat "$dir/version" 2>/dev/null || true)" != "$C3C_VERSION" ]]; then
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
fi
echo "$dir/c3c"
