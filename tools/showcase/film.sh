#!/usr/bin/env bash
# Portraits and a film of the soldier in both styles, without a monitor. Usage: tools/showcase/film.sh <output folder>
set -euo pipefail
cd "$(dirname "$0")/../.."
out="$(realpath -m "$1")"
mkdir -p "$out/front" "$out/top"
[[ -f /opt/lavapipe/lvp_icd.json ]] && export VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json
shoot() { # size, arguments of soldiers.gd
    timeout 300 xvfb-run -a -s "-screen 0 ${1}x24" "${GODOT:-godot}" --path . --resolution "$1" \
        -s res://tools/showcase/soldiers.gd -- "${@:2}" 2>&1 | grep -E "SCRIPT|\.gd:" || true
}
shoot 1600x900 "$out" still
shoot 1280x560 "$out/front" front 0 2 &
shoot 1280x560 "$out/front" front 1 2 &
shoot 1280x560 "$out/top" top 0 2 &
shoot 1280x560 "$out/top" top 1 2 &
wait
ffmpeg -loglevel error -y -framerate 25 -i "$out/front/%04d.png" -framerate 25 -i "$out/top/%04d.png" \
    -filter_complex vstack -c:v libx264 -pix_fmt yuv420p -crf 18 -movflags +faststart "$out/soldiers.mp4"
