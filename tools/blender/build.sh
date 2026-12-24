#!/usr/bin/env bash
# Rebuilds assets/models from the scripts in this folder: all of them, or only those named (build.sh soldier weapons).
set -euo pipefail
cd "$(dirname "$0")/../.."
if [[ $# -eq 0 ]]; then
    set -- $(cd tools/blender && ls ./*.py | sed 's|./||; s|\.py$||' | grep -v '^shapes$')
fi
export OUT_LINES="triangles|Error|line |voxels"
printf '%s\n' "$@" | xargs -P 3 -I{} bash -c 'set -o pipefail
    blender -b --python-exit-code 1 -P "tools/blender/{}.py" 2>&1 | grep -E "$OUT_LINES"'
