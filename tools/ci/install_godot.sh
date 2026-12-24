#!/usr/bin/env bash
# Installs the Godot editor binary for CI (Linux) as ~/.local/bin/godot.
set -euo pipefail
version="${1:-4.7.2}"
dir="$HOME/.local/godot-$version"
if [[ ! -x "$dir/godot" ]]; then
    mkdir -p "$dir"
    curl -sSLf -o "$dir/godot.zip" \
        "https://github.com/godotengine/godot/releases/download/$version-stable/Godot_v$version-stable_linux.x86_64.zip"
    unzip -q -o "$dir/godot.zip" -d "$dir"
    mv "$dir/Godot_v$version-stable_linux.x86_64" "$dir/godot"
    rm "$dir/godot.zip"
fi
mkdir -p "$HOME/.local/bin"
ln -sf "$dir/godot" "$HOME/.local/bin/godot"
echo "$HOME/.local/bin" >> "${GITHUB_PATH:-/dev/null}"
"$dir/godot" --version
