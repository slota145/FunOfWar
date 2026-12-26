#!/bin/bash
# Draws the paper maps again; run it after every change of a place. Usage: tools/maps/make_maps.sh <folder for the notes>
set -e
cd "$(dirname "$0")/../.."
mkdir -p "$1"
timeout 100 godot --headless --path . -s res://tools/maps/dump_ground.gd -- "$1"
for name in bridge beach training_range; do
	python3 tools/maps/draw_map.py "$1" $name assets/maps/${name}_paper.jpg ui/fonts/baloo2_800.ttf &
done
wait
