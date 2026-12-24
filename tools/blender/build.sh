#!/usr/bin/env bash
# Rebuilds assets/models from the scripts in this folder.
set -euo pipefail
cd "$(dirname "$0")/../.."
blender -b --python-exit-code 1 -P tools/blender/soldier.py 2>&1 | grep -E "triangles|Error|line " 
