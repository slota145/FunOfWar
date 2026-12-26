"""Draws the paper staff map of a place from the notes of dump_ground.gd.

Usage: draw_map.py <folder with the notes> <name> <picture.png>
"""
import json
import math
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

folder, name, target = sys.argv[1:4]
random.seed(5)
rng = np.random.default_rng(5)
SIDE = 1280
OVER = 2  # drawn larger, then made smaller for smooth lines
info = json.load(open(f"{folder}/{name}.json"))
n = info["count"]
metres = n * 0.25
heights = np.fromfile(f"{folder}/{name}.heights", np.float32).reshape(n, n)
marks = np.fromfile(f"{folder}/{name}.marks", np.uint8).reshape(n, n)
big = SIDE * OVER
k = big / metres  # pixels a metre

INK = (74, 56, 38)
PAPER = np.array([233, 216, 176], float)


def smooth(values, blur=1.6):
    """A grid of the ground as a smooth picture."""
    soft = ndimage.gaussian_filter(values.astype(np.float32), blur, mode="nearest")
    return np.asarray(Image.fromarray(soft).resize((big, big), Image.BICUBIC))


def at(x, z):
    return (x + metres / 2) * k, (z + metres / 2) * k


# --- the washes ---
image = np.empty((big, big, 3))
image[:] = PAPER
low = smooth(heights, 5)
shade = ndimage.gaussian_filter(smooth(heights, 3), 4)
slope = np.gradient(shade, axis=0) + np.gradient(shade, axis=1)
image *= 1 + np.clip(slope * k * 0.22, -0.09, 0.07)[..., None]


def wash(share, color, strength):
    """Watercolour: a little darker where it dries, at the edge."""
    edge = np.clip(1 - np.abs(share - 0.55) * 5, 0, 1) * 0.35
    a = np.clip((share - 0.42) * 7, 0, 1) * strength
    a = np.clip(a + edge * (share > 0.42) * strength, 0, 1)[..., None]
    image[:] = image * (1 - a) + image * np.array(color) / 255 * a


trees = [t for t in info["things"] if t[0].startswith("tree")]
wood = np.zeros((n, n), np.float32)
for t in trees:
    x, z = int((t[1] + metres / 2) * 4), int((t[2] + metres / 2) * 4)
    if 0 <= x < n and 0 <= z < n:
        wood[z, x] += 1
wood = ndimage.gaussian_filter(wood, 9)
wash(smooth(np.clip(wood * 130, 0, 1), 3), (172, 202, 140), 0.95)
wash(smooth(marks == 11), (252, 214, 120), 0.75)  # wheat
wash(smooth(marks == 12), (206, 164, 122), 0.8)  # ploughed
wash(smooth(marks == 13), (190, 200, 130), 0.8)  # garden
wash(smooth(marks == 14), (196, 214, 140), 0.7)  # orchard
wash(smooth(marks == 3), (214, 178, 134), 0.6)
water = smooth(ndimage.binary_closing(marks == 1, iterations=2), 1.4)
road = smooth(marks == 2, 1.4)
crossing = (marks == 2) & (ndimage.uniform_filter((marks == 1).astype(float), 41) > 0.25)

# --- lines of the same height ---
flat = (water < 0.4) & (road < 0.4)
for step in np.arange(-4, 20, 0.75):
    line = np.abs(low - step - 0.31) / np.maximum(np.hypot(*np.gradient(low)), 2e-4)
    a = np.clip(1.6 - line, 0, 1) * 0.42 * flat
    image = image * (1 - a[..., None]) + np.array([176, 122, 72]) * a[..., None]

wash(water, (158, 208, 248), 1.0)
picture = Image.fromarray(np.clip(image, 0, 255).astype(np.uint8))
draw = ImageDraw.Draw(picture)


def outline(share, color, wide):
    global picture, draw
    grow = np.hypot(*np.gradient(share))
    a = np.clip(wide - np.abs(share - 0.5) / np.maximum(grow, 1e-3), 0, 1)
    mask = Image.fromarray((a * 255).astype(np.uint8))
    picture.paste(Image.new("RGB", (big, big), color), (0, 0), mask)


outline(water, (62, 104, 124), 3.4)
# cliffs: short strokes down the slope
fall_z, fall_x = np.gradient(ndimage.gaussian_filter(heights, 1.0), 0.25)
steep = np.hypot(fall_x, fall_z)
for z in range(2, n - 2) if name == "beach" else ():
    for x in range(2, n - 2):
        if steep[z, x] > 1.5 and steep[z, x] >= steep[z - 1:z + 2, x - 1:x + 2].max() - 0.12 and (x + z) % 2 == 0 and marks[z, x] != 2:
            px, py = (x + 0.5) * 0.25 * k, (z + 0.5) * 0.25 * k
            dx, dy = -fall_x[z, x] / steep[z, x], -fall_z[z, x] / steep[z, x]
            draw.line([(px - dx * 6, py - dy * 6), (px + dx * 13, py + dy * 13)], fill=(112, 84, 58), width=3)
fill = Image.fromarray((np.clip((road - 0.45) * 8, 0, 1) * 255).astype(np.uint8))
picture.paste(Image.new("RGB", (big, big), (243, 229, 192)), (0, 0), fill)
outline(road, (128, 92, 58), 2.6)
bridge = smooth(crossing, 0.8)
outline(np.where(bridge > 0.3, road, 0), INK, 5.0)
draw = ImageDraw.Draw(picture)


# --- signs, a little unsteady as if by hand ---
def shaky(points, color, wide, closed=False):
    out = []
    for i in range(len(points) if closed else len(points) - 1):
        a, b = points[i], points[(i + 1) % len(points)]
        steps = max(1, int(math.dist(a, b) / 28))
        for s in range(steps):
            t = s / steps
            out.append((a[0] + (b[0] - a[0]) * t + random.uniform(-1.3, 1.3), a[1] + (b[1] - a[1]) * t + random.uniform(-1.3, 1.3)))
    out.append(out[0] if closed else points[-1])
    draw.line(out, fill=color, width=wide, joint="curve")


def inside(kind, gap, sign):
    rows = np.argwhere(ndimage.binary_erosion(marks == kind, iterations=3))
    if not len(rows):
        return
    here = {(z, x) for z, x in rows}
    for z in range(0, n, gap):
        for x in range((z // gap % 2) * gap // 2, n, gap):
            if (z, x) in here:
                sign((x + 0.5) * 0.25 * k + random.uniform(-3, 3), (z + 0.5) * 0.25 * k + random.uniform(-3, 3))


inside(11, 8, lambda x, y: [draw.line([(x, y + 9), (x + d, y - 8)], fill=(168, 122, 44), width=3) for d in (-6, 0, 6)])
inside(12, 6, lambda x, y: draw.line([(x - 12, y), (x + 12, y + 2)], fill=(140, 96, 62), width=3))
inside(13, 6, lambda x, y: draw.ellipse([x - 5, y - 5, x + 5, y + 5], outline=(92, 118, 60), width=3))

for t in sorted(info["things"], key=lambda t: t[2]):
    kind, x, z, hx, _, hz, yaw = t
    px, py = at(x, z)
    if kind == "tree_spruce":
        r = 0.95 * k
        draw.polygon([(px, py - r * 1.5), (px + r * 0.8, py + r * 0.6), (px - r * 0.8, py + r * 0.6)], fill=(142, 164, 104))
        shaky([(px, py - r * 1.5), (px + r * 0.8, py + r * 0.6), (px - r * 0.8, py + r * 0.6)], (72, 94, 54), 4, True)
    elif kind.startswith("tree"):
        r = (0.95 if kind != "tree" else 1.1) * k
        draw.ellipse([px - r, py - r, px + r, py + r], fill=(164, 184, 116))
        draw.arc([px - r, py - r, px + r, py + r], random.randint(0, 60), 340 + random.randint(0, 40), fill=(82, 106, 58), width=4)
        draw.arc([px - r * 0.5, py - r * 0.5, px + r * 0.5, py + r * 0.5], 20, 110, fill=(82, 106, 58), width=3)
    elif kind in ("fence", "stone_wall"):
        way = (math.cos(yaw) * hx, -math.sin(yaw) * hx) if hx >= hz else (math.sin(yaw) * hz, math.cos(yaw) * hz)
        shaky([(px - way[0] * k, py - way[1] * k), (px + way[0] * k, py + way[1] * k)], INK if kind == "stone_wall" else (138, 104, 70), 5 if kind == "stone_wall" else 3)
    elif kind == "rock_big":
        r = max(hx, hz) * k * 0.6
        draw.polygon([(px - r, py + r * 0.6), (px - r * 0.4, py - r * 0.7), (px + r * 0.5, py - r * 0.5), (px + r, py + r * 0.6)], fill=(196, 186, 164), outline=(118, 104, 86), width=3)

# --- squares with letters and numbers ---
cell = 20.0 if metres > 100 else 12.0
count = round(metres / cell)
net = Image.new("L", (big, big), 0)
lines = ImageDraw.Draw(net)
font = ImageFont.truetype(sys.argv[4], 50) if len(sys.argv) > 4 else ImageFont.load_default(50)
for i in range(count + 1):
    p = i * cell * k
    lines.line([(p, 0), (p, big)], fill=88, width=3)
    lines.line([(0, p), (big, p)], fill=88, width=3)
for i in range(count):
    p = (i + 0.5) * cell * k
    for far in (32, big - 32):
        lines.text((p, far), chr(65 + i), font=font, fill=215, anchor="mm")
        lines.text((far, p), str(i + 1), font=font, fill=215, anchor="mm")
picture.paste(Image.new("RGB", (big, big), (92, 66, 44)), (0, 0), net)

# --- a life in a pocket: grain, folds, and somebody's coffee ---
image = np.asarray(picture.resize((SIDE, SIDE), Image.LANCZOS)).astype(float)
grain = ndimage.gaussian_filter(rng.normal(size=(SIDE, SIDE)), 1.1) * 2.6 + ndimage.gaussian_filter(rng.normal(size=(SIDE, SIDE)), 40) * 220
light = 1 + np.clip(grain, -9, 9) / 255
rows, columns = np.mgrid[0:SIDE, 0:SIDE]
for share in (1 / 3, 2 / 3):
    for along in (rows, columns):
        off = along - SIDE * share
        light *= 1 - 0.10 * np.exp(-(off / 1.6) ** 2) + 0.05 * np.exp(-((off - 5) / 4) ** 2) - 0.03 * np.exp(-((off + 14) / 14) ** 2)
border = np.minimum(np.minimum(rows, columns), np.minimum(SIDE - 1 - rows, SIDE - 1 - columns))
light *= 1 - 0.14 * np.exp(-border / 26)
image *= light[..., None]
cx, cy, r = SIDE * 0.135, SIDE * 0.635, 70
angle = np.arctan2(rows - cy, columns - cx)
far = np.hypot(rows - cy, columns - cx) + ndimage.gaussian_filter(rng.normal(size=(SIDE, SIDE)), 9) * 16
ring = np.exp(-((far - r) / 4.0) ** 2) * (0.34 + 0.22 * np.sin(angle * 1.0 + 0.7)) + (far < r) * 0.05
image = image * (1 - ring[..., None]) + image * np.array([150, 98, 52]) / 255 * ring[..., None]
Image.fromarray(np.clip(image, 0, 255).astype(np.uint8)).save(target, quality=90)
