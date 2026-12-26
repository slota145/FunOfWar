"""Builds the invasion fleet after docs/references/landing_craft.jpg: the landing boat for people, the ferry for a tank
and a ship to stand on the horizon, and the stakes of the beach.

    blender -b --python-exit-code 1 -P tools/blender/boats.py

Boats face -z and float with the water at y = 0. The bone "ramp" has its hinge at the bow: turn it around x.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, low_poly_faces, rgb, shade, write_glb  # noqa: E402
from soldier import OUT  # noqa: E402

GREY = rgb("5f6d78")
DARK = rgb("434d56")
RUST = rgb("7c4f38")
DECK = rgb("6a7680")
BENCH = rgb("7a5e42")
WOOD = rgb("5e4a37")
ROPE = rgb("3a3f44")


def save(m, name, occlusion=0.5):
    faces = low_poly_faces(m, occlusion)
    write_glb(os.path.join(OUT, name + ".glb"), name, faces, m.bones)
    print("%s: %d triangles" % (name, sum(len(p) - 2 for p, _, _ in faces)))


def hull(m, stations, wall, floor, top):
    """Two walls and a bottom. stations: (z, half of the width, keel)."""
    for side in (-1, 1):
        rings = []
        for z, half, keel, rise in stations:
            inner = half - wall
            rings.append([Vector((side * x, y, z)) for x, y in ((half - 0.34, keel), (half - 0.03, 0.16), (half, top + rise), (inner, top + rise),
                                                                 (inner, 0.17), (half - wall - 0.24, floor - 0.02), (half - 0.52, keel))])
        m.loft(rings, GREY, "body", jitter=0.02)
        part = m.parts[-1]
        tones = [RUST, GREY, shade(GREY, 0.22), shade(DARK, 0.12), shade(DARK, 0.06), DARK, RUST]
        for i in range((len(rings) - 1) * 7):
            part.colors[i] = shade(tones[i % 7], m.rng.uniform(-0.05, 0.05))
    m.loft([[Vector((x, y, z)) for x, y in ((-(half - 0.3), keel), (half - 0.3, keel), (half - wall - 0.2, floor), (-(half - wall - 0.2), floor))]
            for z, half, keel, _ in stations], shade(DECK, -0.12), "body")
    # a rubbing strake along each side
    for side in (-1, 1):
        m.tube([(side * (half + 0.02), top * 0.45 + rise * 0.5, z) for z, half, _, rise in stations], [0.05] * len(stations), shade(GREY, -0.18), "body", 4)


def ramp(m, bow, half, floor, tall, lean):
    """The door in the bow, closed; the cleats are on its inner side."""
    top = (floor + tall, bow - lean)
    m.loft([[Vector((x, y, z + d)) for x, d in ((-half, 0.0), (half, 0.0), (half, -0.12), (-half, -0.12))]
            for y, z in ((floor - 0.05, bow), (floor + tall * 0.5, bow - lean * 0.42), top)], shade(GREY, 0.05), "ramp")
    for i in range(7):
        k = (i + 0.7) / 7.6
        for x in (-0.5, 0.5):
            m.box((x * half, floor + tall * k, bow - lean * k + 0.03), (half * 0.66, 0.06, 0.07), DARK, "ramp")
    for x in (-1, 1):
        m.box((x * (half - 0.05), floor + tall * 0.5, bow - lean * 0.5 - 0.02), (0.11, tall + 0.04, 0.17), shade(GREY, -0.12), "ramp", (-14, 0, 0))


def ribs(m, z0, z1, count, half, wall, floor, top):
    for i in range(count):
        z = z0 + (z1 - z0) * i / (count - 1)
        for x in (-1, 1):
            m.box((x * (half - wall - 0.03), (floor + top) / 2, z), (0.07, top - floor - 0.06, 0.07), DARK, "body")
            m.box((x * (half + 0.03), top - 0.10, z), (0.09, 0.26, 0.06), shade(GREY, -0.05), "body", taper=(1.5, 1))
    for i in range(count * 2):  # rivets
        z = z0 + (z1 - z0) * (i + 0.5) / (count * 2)
        for x in (-1, 1):
            m.box((x * (half + 0.005), 0.30, z), (0.035, 0.045, 0.045), shade(GREY, 0.22), "body")


def screw(m, x, stern):
    m.tube([(x, -0.38, stern - 0.5), (x, -0.42, stern + 0.22)], 0.05, DARK, "body", 5)
    m.box((x, -0.40, stern + 0.42), (0.06, 0.52, 0.32), RUST, "body")
    for turn in (20, 110):
        m.box((x, -0.42, stern + 0.2), (0.07, 0.42, 0.05), rgb("8a7648"), "body", (0, 0, turn))


def landing_boat():
    bow, stern, half, floor, top = -3.5, 3.6, 1.5, -0.12, 1.08
    m = Model({"body": (None, (0, 0, 0)), "ramp": ("body", (0, floor, bow))}, 12)
    hull(m, [(bow, 1.32, -0.22, 0.30), (bow + 1.3, 1.46, -0.56, 0.08), (0.4, half, -0.62, 0.0), (2.4, half, -0.6, 0.0), (stern, 1.28, -0.42, 0.03)], 0.13, floor, top)
    ramp(m, bow, 1.18, floor, 1.72, 0.42)
    ribs(m, bow + 1.5, 1.7, 6, half, 0.13, floor, top)
    for x in (-1, 1):
        for k in (0.0, 0.17):
            m.box((x * (1.14 - k), 0.30, -0.3), (0.14, 0.05, 3.6), BENCH, "body")
        for z in (-1.9, -0.3, 1.3):
            m.box((x * 1.06, 0.08, z), (0.26, 0.38, 0.06), DARK, "body")
        m.tube([(x * 1.40, 0.95, bow + 1.4), (x * 1.25, 1.42, bow - 0.28)], 0.018, ROPE, "body", 3)
    # the deck of the helmsman over the engine
    m.box((0, 0.42, 2.92), (2.50, 1.02, 1.28), DECK, "body")
    m.box((0, 0.955, 3.0), (1.0, 0.06, 0.7), shade(DECK, 0.12), "body")
    m.box((0.55, 0.62, 2.10), (0.62, 1.16, 0.42), shade(GREY, 0.06), "body")
    for i in range(8):  # a wheel to steer with
        from math import cos, pi, sin
        a, b = 2 * pi * i / 8, 2 * pi * (i + 1) / 8
        m.tube([(0.55 + 0.21 * cos(a), 1.32 + 0.21 * sin(a), 2.36), (0.55 + 0.21 * cos(b), 1.32 + 0.21 * sin(b), 2.36)], 0.022, WOOD, "body", 4)
    m.box((0.55, 1.32, 2.33), (0.36, 0.04, 0.03), WOOD, "body")
    m.box((0.55, 1.32, 2.33), (0.04, 0.36, 0.03), WOOD, "body")
    for x in (-0.95, 0.95):
        m.box((x, 1.02, 3.3), (0.10, 0.18, 0.10), DARK, "body")
        m.box((x, 1.12, 3.3), (0.12, 0.05, 0.32), DARK, "body")
        m.tube([(x * 0.7, 0.36, stern - 0.1), (x * 0.7, 0.36, stern + 0.16)], 0.10, DARK, "body", 7)
    screw(m, 0, stern)
    save(m, "landing_boat")


def tank_ferry():
    bow, stern, half, floor, top = -4.7, 5.0, 2.15, 0.0, 1.32
    m = Model({"body": (None, (0, 0, 0)), "ramp": ("body", (0, floor, bow))}, 14)
    hull(m, [(bow, 1.98, -0.16, 0.36), (bow + 1.6, 2.11, -0.66, 0.10), (0.5, half, -0.74, 0.0), (3.4, half, -0.72, 0.0), (stern, 1.94, -0.45, 0.04)], 0.19, floor, top)
    ramp(m, bow, 1.76, floor, 2.15, 0.52)
    ribs(m, bow + 1.7, 1.6, 7, half, 0.19, floor, top)
    for x in (-1, 1):
        m.box((x * 1.12, 0.02, -1.4), (0.52, 0.05, 6.2), DARK, "body")  # tracks for the tracks
        m.tube([(x * 2.02, 1.25, bow + 1.7), (x * 1.86, 1.82, bow - 0.35)], 0.022, ROPE, "body", 3)
        m.tube([(x * 1.42, 1.62, 2.7), (x * 1.42, 1.62, 3.9)], 0.24, rgb("98a08a"), "body", 8)
        for z in (2.95, 3.65):
            m.box((x * 1.42, 1.55, z), (0.55, 0.40, 0.08), DARK, "body")
        m.box((x * (half + 0.01), 0.62, 3.0), (0.05, 0.36, 0.55), DARK, "body")
        for k in range(3):
            m.box((x * 1.45, 0.35 + 0.28 * k, stern + 0.06), (0.42, 0.05, 0.07), DARK, "body")
        screw(m, x * 1.0, stern)
    m.box((0, 0.60, 3.38), (4.0, 1.44, 3.1), DECK, "body")
    m.box((0, 2.05, 2.75), (1.50, 1.55, 1.35), shade(GREY, 0.05), "body", bevel=0.22)
    m.box((0, 2.87, 2.75), (1.66, 0.12, 1.50), shade(GREY, 0.18), "body", bevel=0.05)
    for x in (-0.38, 0.38):
        m.box((x, 2.42, 2.07), (0.46, 0.24, 0.05), rgb("1f262b"), "body")
        m.box((x * 2.0, 2.42, 2.75), (0.05, 0.24, 0.5), rgb("1f262b"), "body")
    m.tube([(0.92, 1.3, 3.3), (0.92, 2.75, 3.3), (0.92, 2.98, 3.5)], 0.10, RUST, "body", 6)
    m.tube([(-0.55, 2.9, 2.5), (-0.55, 3.18, 2.5)], 0.04, DARK, "body", 5)
    m.box((-0.55, 3.24, 2.46), (0.24, 0.24, 0.22), shade(GREY, 0.2), "body")
    m.tube([(0.4, 2.9, 3.0), (0.4, 4.1, 3.0)], 0.022, DARK, "body", 4)
    m.box((0, 1.35, 4.2), (1.1, 0.08, 0.7), DARK, "body")
    save(m, "tank_ferry")


def far_ship():
    """Forty metres of worries on the horizon."""
    m = Model({"body": (None, (0, 0, 0))}, 5)
    tone = rgb("6d7a84")
    m.loft([[Vector((-w, y0, z)), Vector((w, y0, z)), Vector((w * 1.12, y1, z - lift)), Vector((-w * 1.12, y1, z - lift))]
            for z, w, y0, y1, lift in ((-19, 0.25, -1.0, 4.4, 1.6), (-12, 2.4, -1.0, 3.5, 0.4), (-2, 3.0, -1.0, 2.9, 0), (12, 2.9, -1.0, 2.9, 0), (19, 2.0, -1.0, 3.3, 0))],
           tone, "body")
    m.box((0, 4.3, 7.0), (4.4, 2.8, 8.0), shade(tone, 0.12), "body")
    m.box((0, 6.9, 4.8), (3.6, 2.4, 3.2), shade(tone, 0.2), "body")
    m.box((0, 7.2, 3.15), (3.2, 0.7, 0.1), rgb("27313a"), "body")
    m.tube([(0, 5.6, 9.0), (0, 10.2, 9.5)], 1.0, shade(tone, -0.1), "body", 8)
    m.tube([(0, 10.2, 9.5), (0, 11.0, 9.6)], 1.04, rgb("33383c"), "body", 8)
    for z, high in ((-5.5, 13.5), (5.4, 14.5)):
        m.tube([(0, 3.0, z), (0, high, z)], 0.16, DARK, "body", 4)
        m.tube([(0, high - 5, z), (0, 5.0, z - 5.5)], 0.10, DARK, "body", 4)
    for z in (-12.5, -9.0):
        m.box((0, 4.0, z), (2.0, 1.0, 2.0), shade(tone, -0.05), "body")
    m.tube([(0, 4.3, -13.4), (0, 4.9, -16.5)], 0.17, DARK, "body", 5)
    save(m, "far_ship", 0.35)


def beach_stake():
    """A pole driven slantwise into the sand against boats, bound to a prop behind it."""
    m = Model({"body": (None, (0, 0, 0))}, 9)
    m.tube([(0, -0.4, 0.35), (0, 0.75, -0.10), (0, 1.75, -0.50)], [0.115, 0.105, 0.085], WOOD, "body", 6)
    m.tube([(0.02, -0.3, -0.95), (0, 1.22, -0.30)], 0.07, shade(WOOD, -0.12), "body", 5)
    m.tube([(0, 1.08, -0.26), (0, 1.22, -0.32)], 0.135, rgb("9a8258"), "body", 6)
    save(m, "beach_stake")


landing_boat()
tank_ferry()
far_ship()
beach_stake()
