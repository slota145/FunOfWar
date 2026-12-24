#!/usr/bin/env bash
# Stops publishing when a change that a .pck cannot carry is about to go out without a BASE_LEVEL bump
# (scripts/core/updater.gd). Compares HEAD with the commit of the currently published version.json.
# Files a pack cannot carry: project.godot, export_presets.cfg, scripts/core/updater.gd, the Godot version.
# Usage: tools/ci/check_base_level.sh <published version.json URL> <new build/version.json>
set -euo pipefail

url="$1"
new="$2"
old="$(mktemp)"
trap 'rm -f "$old"' EXIT
if ! curl -sSLf -o "$old" "$url"; then
    echo "No published version yet: nothing to compare."
    exit 0
fi
field() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$1" "$2"; }
old_commit="$(field "$old" commit)"
old_base="$(field "$old" base)"
new_base="$(field "$new" base)"
echo "Published: build $(field "$old" build), commit $old_commit, base $old_base. New base: $new_base."
if [[ "$new_base" -lt "$old_base" ]]; then
    echo "::error::BASE_LEVEL went down ($old_base -> $new_base)."
    exit 1
fi
if [[ "$new_base" -gt "$old_base" ]]; then
    echo "BASE_LEVEL bumped: players get a full download."
    exit 0
fi
reasons=()
[[ "$(field "$old" godot)" == "$(field "$new" godot)" ]] || reasons+=("Godot version")
if git cat-file -e "$old_commit^{commit}" 2>/dev/null; then
    changed="$(git diff --name-only "$old_commit" HEAD -- project.godot export_presets.cfg scripts/core/updater.gd)"
    [[ -z "$changed" ]] || reasons+=($changed)
else
    echo "::warning::Published commit $old_commit not in history; cannot compare files."
fi
if (( ${#reasons[@]} )); then
    echo "::error::Changed without a BASE_LEVEL bump: ${reasons[*]}. Bump BASE_LEVEL in scripts/core/updater.gd."
    exit 1
fi
echo "OK: the update fits into a .pck."
