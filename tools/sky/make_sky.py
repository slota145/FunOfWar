#!/usr/bin/env python3
"""The sky of the battlefield -> assets/sky/day.webp: a warm afternoon with big painted clouds
(docs/references/map_horizon.jpg). A panorama: up is the top edge, the horizon lies in the middle.

Usage: tools/sky/make_sky.py    Needs: pillow, numpy, scipy.
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

W, H = 2048, 1024
OUT = Path(__file__).resolve().parents[2] / "assets/sky/day.webp"
SUN = 0.60  # where the light comes from, as a share of the width
rng = np.random.default_rng(44)


def color(code):
    return np.array([int(code[i:i + 2], 16) for i in (0, 2, 4)], float)


def mix(a, b, k):
    return a + (b - a) * k[..., None]


def gradient():
    """From blue above to gold at the horizon; below it lies haze (the ground hides it)."""
    up = np.clip(1 - np.arange(H) / (H / 2), 0, 1)
    stops = [0.0, 0.05, 0.16, 0.36, 1.0]
    colors = np.array([color(c) for c in ("eed9ab", "ecd9b2", "cfd6c4", "9dbccb", "6295bd")])
    out = np.stack([np.interp(up, stops, colors[:, k]) for k in range(3)], axis=-1)
    return np.repeat(out[:, None], W, axis=1)


def cloud(canvas, cx, base, wide, tall):
    """Round puffs on a flat base, lit from the sun's side; the colours come in a few soft steps like brush strokes."""
    room = int(max(wide, tall) * 1.3) + 20
    size = 2 * room
    field = np.zeros((size, size))
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    count = int(16 + wide / 7)
    for _ in range(count):
        x = rng.normal(0, 0.40) * wide
        reach = max(0.0, 1 - (abs(x) / wide) ** 1.6)
        y = rng.random() ** 1.4 * tall * reach
        r = (0.13 + 0.17 * rng.random()) * tall * (0.6 + 0.6 * reach) + 5
        far = np.hypot(xx - room - x, (yy - room + y) * 1.12) / r
        field = np.maximum(field, np.sqrt(np.clip(1 - far ** 2, 0, 1)) * r)
    rough = ndimage.gaussian_filter(rng.standard_normal((size, size)), 5) * 5
    field = np.where(field > 0, field + rough * tall * 0.05, 0)
    field *= np.clip((room + tall * 0.10 - yy) / (tall * 0.12), 0, 1)
    soft = ndimage.gaussian_filter(field, 1.6)
    alpha = np.clip(soft / 5.0, 0, 1)
    side = -1 if cx / W > SUN else 1
    gy, gx = np.gradient(ndimage.gaussian_filter(field, 3.0))
    light = 0.55 + 0.55 * (-gx * side * 0.55 + gy * 0.85) + 0.30 * (room - yy) / tall
    light = ndimage.gaussian_filter(np.clip(light, 0, 1), 1.2)
    steps = np.array([0.0, 0.28, 0.5, 0.72, 1.0])
    colors = np.array([color(c) for c in ("a5abb0", "c3bdb1", "e2d3b6", "f7e8c8", "fffaea")])
    rgb = np.stack([np.interp(light, steps, colors[:, k]) for k in range(3)], axis=-1)
    top = int(base) - room
    for y in range(max(0, top), min(H // 2 + 8, top + size)):
        row = y - top
        xs = (np.arange(size) + int(cx) - room) % W
        a = alpha[row][:, None] * 0.96
        canvas[y, xs] = canvas[y, xs] * (1 - a) + rgb[row] * a


def main():
    sky = gradient()
    yy, xx = np.mgrid[0:H, 0:W].astype(float)
    # the glow on the side of the sun
    glow = np.exp(-(((xx / W - SUN + 0.5) % 1 - 0.5) / 0.16) ** 2 - ((yy - H * 0.43) / (H * 0.16)) ** 2)
    sky = mix(sky, color("ffe9b8"), glow * 0.65)
    # thin veils high above
    veil = ndimage.gaussian_filter(rng.standard_normal((H, W)), (7, 70), mode="wrap")
    veil = np.clip(veil / veil.std() * 0.5 - 0.35, 0, 1) * np.clip((H * 0.40 - yy) / (H * 0.2), 0, 1)
    sky = mix(sky, color("eef0e6"), veil * 0.55)
    # far clouds low over the horizon, then the great ones
    for _ in range(26):
        cloud(sky, rng.random() * W, H * (0.468 + 0.015 * rng.random()), 40 + 70 * rng.random(), 16 + 20 * rng.random())
    for i in range(9):
        cloud(sky, (i + 0.2 + 0.6 * rng.random()) * W / 9, H * (0.42 + 0.03 * rng.random()), 95 + 80 * rng.random(), 60 + 60 * rng.random())
    for i in range(5):
        cloud(sky, (i + rng.random()) * W / 5, H * (0.24 + 0.08 * rng.random()), 90 + 60 * rng.random(), 38 + 26 * rng.random())
    haze = np.clip(1 - np.abs(yy - H * 0.5) / (H * 0.055), 0, 1)
    sky = mix(sky, color("e9d8b0"), haze * 0.75)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(sky, 0, 255).astype(np.uint8)).save(OUT, quality=88)
    print(OUT, OUT.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main()
