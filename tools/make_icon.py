"""Draws assets/icon.png: a helmet made of blocks on khaki (Pillow). Usage: python3 tools/make_icon.py"""
from PIL import Image, ImageDraw

ROWS = [
    "................",
    "................",
    ".....hhhhhh.....",
    "...hhHHHHhhhh...",
    "..hhHHHhhhhhhd..",
    "..hHHhhhhhhhdd..",
    ".hhHhhhhhhhhhdd.",
    ".hhhhhhhhhhhddd.",
    "ddddddddddddddddd"[:16],
    "...ssssssssss...",
    "...seessssees...",
    "...seessssees...",
    "...sssSSSSsss...",
    "....mmmmmmmm....",
    ".....ssssss.....",
    "................",
]
COLORS = {".": "#8a8a4c", "h": "#4f5a34", "H": "#6d7a48", "d": "#39422a", "s": "#dba77e", "S": "#c48c64",
          "e": "#2a211c", "m": "#6b4a2c"}
CELL = 32
image = Image.new("RGB", (CELL * 16, CELL * 16))
draw = ImageDraw.Draw(image)
for y, row in enumerate(ROWS):
    for x, key in enumerate(row):
        draw.rectangle((x * CELL, y * CELL, (x + 1) * CELL - 1, (y + 1) * CELL - 1), fill=COLORS[key])
image.save("assets/icon.png")
