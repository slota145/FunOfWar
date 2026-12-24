#!/usr/bin/env bash
# Builds every version of the game into build/ (locally on Linux and in CI):
#   FunOfWar.apk, FunOfWar-windows.zip, FunOfWar-linux.zip  - full installs,
#   game-android.pck, game-desktop.pck                       - the game alone, for updates inside the game,
#   version.json                                             - build, commit, base level, pack sizes and SHA-256.
# The build number (commit count) goes into build_info.json inside the game (Updater compares it).
# Installs what is missing the first time: Godot export templates (only the needed files, without the whole
# 1.3 GB archive), Android build-tools, editor paths to the Android SDK and Java.
# Signing: the test key from the repository (tools/android/debug.keystore, password "android"), the same
# everywhere, so a new APK installs over the old one. It is NOT a Google Play key.
# Usage: tools/build.sh          (GODOT=<path> to use another Godot binary)
set -euo pipefail

project="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-godot}"
version="4.7.2"
templates="$HOME/.local/share/godot/export_templates/$version.stable"
sdk="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-/opt/android-sdk}}"
settings="$HOME/.config/godot/editor_settings-4.7.tres"
java_home="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
out="$project/build"
needed=(version.txt android_release.apk android_debug.apk linux_release.x86_64 windows_release_x86_64.exe)

missing=()
for f in "${needed[@]}"; do [[ -f "$templates/$f" ]] || missing+=("$f"); done
if (( ${#missing[@]} )); then
    echo "Downloading Godot $version export templates: ${missing[*]}"
    mkdir -p "$templates"
    (cd "$templates" && python3 "$project/tools/android/remote_unzip.py" \
        "https://github.com/godotengine/godot/releases/download/$version-stable/Godot_v$version-stable_export_templates.tpz" \
        "${missing[@]}")
fi

if ! ls "$sdk"/build-tools/*/apksigner >/dev/null 2>&1; then
    echo "Installing Android SDK build-tools..."
    mkdir -p "$sdk/cmdline-tools"
    tmp="$(mktemp -d)"
    curl -sSLf -o "$tmp/t.zip" https://dl.google.com/android/repository/commandlinetools-linux-13114758_latest.zip
    unzip -q "$tmp/t.zip" -d "$tmp"
    rm -rf "$sdk/cmdline-tools/latest" && mv "$tmp/cmdline-tools" "$sdk/cmdline-tools/latest"
    rm -rf "$tmp"
    yes | "$sdk/cmdline-tools/latest/bin/sdkmanager" --sdk_root="$sdk" "build-tools;35.0.0" "platform-tools" >/dev/null
fi

# editor settings: the first Godot start creates the file
[[ -f "$settings" ]] || "$godot" --headless --path "$project" --quit >/dev/null 2>&1 || true
python3 - "$settings" "$sdk" "$java_home" <<'PY'
import os, sys
path, sdk, java = sys.argv[1:]
want = {"export/android/android_sdk_path": sdk, "export/android/java_sdk_path": java}
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    lines = ['[gd_resource type="EditorSettings" format=3]', "", "[resource]"]
lines = [l for l in lines if l.split(" = ")[0] not in want]
lines += ['%s = "%s"' % kv for kv in want.items()]
open(path, "w", encoding="utf-8").write("\n".join(lines) + "\n")
PY

for kind in DEBUG RELEASE; do
    export "GODOT_ANDROID_KEYSTORE_${kind}_PATH=$project/tools/android/debug.keystore"
    export "GODOT_ANDROID_KEYSTORE_${kind}_USER=androiddebugkey"
    export "GODOT_ANDROID_KEYSTORE_${kind}_PASSWORD=android"
done

build="$(git -C "$project" rev-list --count HEAD)"
commit="$(git -C "$project" rev-parse --short HEAD)"
game_version="$(grep -m1 '^config/version=' "$project/project.godot" | cut -d'"' -f2)"
base="$(grep -m1 '^const BASE_LEVEL' "$project/scripts/core/updater.gd" | grep -o '[0-9]\+')"
printf '{"build": %d, "commit": "%s"}\n' "$build" "$commit" > "$project/build_info.json"

rm -rf "$out" && mkdir -p "$out/windows" "$out/linux"
"$godot" --headless --path "$project" --import >/dev/null 2>&1 || true
export_one() {  # mode preset file
    echo "Exporting $2 ($1) -> ${3#"$project"/}"
    "$godot" --headless --path "$project" "--export-$1" "$2" "$3" >"$out/export.log" 2>&1 || true
    if [[ ! -s "$3" ]]; then
        grep -E "ERROR|error" "$out/export.log" | head -20
        echo "Export failed: $3" >&2
        exit 1
    fi
}
export_one release Android "$out/FunOfWar.apk"
export_one pack Android "$out/game-android.pck"
export_one release Windows "$out/windows/FunOfWar.exe"
export_one release Linux "$out/linux/FunOfWar.x86_64"
export_one pack Linux "$out/game-desktop.pck"
rm -f "$out/export.log"
(cd "$out/windows" && zip -q -r "$out/FunOfWar-windows.zip" .)
(cd "$out/linux" && zip -q -r "$out/FunOfWar-linux.zip" .)
rm -rf "$out/windows" "$out/linux"

pack_info() {
    printf '{"size": %d, "sha256": "%s"}' "$(stat -c %s "$1")" "$(sha256sum "$1" | cut -d' ' -f1)"
}
printf '{"build": %d, "commit": "%s", "version": "%s", "godot": "%s", "base": %d, "packs": {"android": %s, "desktop": %s}}\n' \
    "$build" "$commit" "$game_version" "$version" "$base" \
    "$(pack_info "$out/game-android.pck")" "$(pack_info "$out/game-desktop.pck")" > "$out/version.json"
rm -f "$project/build_info.json"
ls -lh "$out"
cat "$out/version.json"
