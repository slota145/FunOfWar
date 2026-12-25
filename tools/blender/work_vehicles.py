"""Builds the machines of the scrapyard after docs/references/{work_vehicles,scrapyard}.jpg.

    blender -b --python-exit-code 1 -P tools/blender/work_vehicles.py

work_truck, bulldozer, crane, crane_grab and scrap_container, in metres, fronts at -z. Every group of parts that people
mount in the workshop has its own bone, so the game can hide what is not there yet (scripts/art/machine_rig.gd):

    work_truck:  body (frame), hood, cab, bed, wheel_*; the bed's floor is at y 1.12, inside x -1.0..1.0, z -0.05..2.45
    bulldozer:   hull (frame), track_*, wheel_*, engine, seat, blade (turns around its arms' joints)
    crane:       hull, track_*, wheel_*, turret (the house), boom (lies along -z; BOOM metres long), gantry
    crane_grab:  body hangs at its origin, claw_0..4 turn around their hinges; as built they are open
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

import trucks as T  # noqa: E402
from shapes import Model, rgb, shade, write_glb  # noqa: E402
from soldier import OUT, STEEL  # noqa: E402
from tanks import Tank  # noqa: E402

OLIVE = rgb("5b6241")
WOOD = rgb("7d583c")
IRON = rgb("55585a")
BLADE = rgb("6b6d6d")
RUST = rgb("6c4735")
RUST_LIGHT = rgb("80543c")
MOSS = rgb("5d6147")
TRACK = rgb("4a4744")
TRACK_RUST = rgb("5a463b")
SEAT = rgb("3a302b")
GLASS = rgb("6d8494")
VOID = rgb("26282a")
LAMP = rgb("e4e0cc")
BOOM = 7.4


def work_truck():
    r = 0.50
    m = Model(T.wheel_bones([(0.86, r, -1.85), (0.86, r, 1.42)]), 8)
    paint, dark, light = OLIVE, shade(OLIVE, -0.2), shade(OLIVE, 0.09)
    for bone in ("hood", "cab", "bed"):
        m.bones[bone] = ("body", (0, 0, 0))

    def bind(start, bone):
        for part in m.parts[start:]:
            part.weights = [{bone: 1.0}] * len(part.verts)

    # the frame
    T.running_gear(m, paint, 0.92, -2.50, 2.50, (-1.85, 1.42), r)
    T.beam(m, [(-1.02, 0.80, -2.56), (1.02, 0.80, -2.56)], 0.10, 0.22, IRON, "body")
    for x in (-1, 1):
        T.hook(m, x * 0.42, 0.86, -2.64, shade(IRON, -0.2))
        m.box((x * 0.40, 0.82, -2.46), (0.10, 0.14, 0.16), dark, "body")
        m.tube([(x * 0.80, 0.70, -0.02), (x * 0.80, 0.70, 0.66)], 0.18, shade(IRON, 0.05), "body", 8)
        for z in (0.10, 0.54):
            m.tube([(x * 0.80, 0.70, z - 0.02), (x * 0.80, 0.70, z + 0.02)], 0.192, shade(IRON, -0.25), "body", 8)
    m.tube([(0, 0.88, 2.48), (0, 0.88, 2.66)], 0.05, IRON, "body", 6)
    m.tube([(0, 0.98, 2.70), (0, 0.88, 2.76), (0, 0.78, 2.70)], 0.03, IRON, "body", 5)

    # engine, bonnet, grille and mudguards
    start = len(m.parts)
    m.box((0, 0.90, -1.85), (0.66, 0.24, 1.0), VOID, "body")
    half = [(1.0, 0.0), (1.0, 0.62), (0.95, 0.80), (0.76, 0.94), (0.40, 0.99), (0.0, 1.0)]
    T.hood(m, [(-2.42, 0.36, 0.86, 1.56, 0.05, 0.03), (-2.36, 0.40, 0.86, 1.63, 0.05, 0.03), (-2.10, 0.44, 0.86, 1.69, 0.02, 0.0),
               (-1.45, 0.58, 0.86, 1.78, 0.0, 0.0), (-1.18, 0.70, 0.86, 1.80, 0.0, 0.0)], half, paint)
    m.box((0, 1.22, -2.46), (0.66, 0.62, 0.05), VOID, "body")
    for i in range(9):
        m.box((-0.32 + i * 0.08, 1.22, -2.50), (0.028, 0.66, 0.04), shade(IRON, 0.02), "body")
    for y in (0.90, 1.55):
        m.box((0, y, -2.495), (0.74, 0.045, 0.06), light, "body")
    T.beam(m, [(0, 1.64, -2.36), (0, 1.71, -2.10), (0, 1.81, -1.20)], 0.022, 0.030, light, "body")
    for x in (-1, 1):
        for i in range(7):
            z = -2.00 + i * 0.085
            m.box((x * (0.452 + (z + 2.10) * 0.215), 1.34, z), (0.030, 0.20, 0.034), light, "body", (0, -12 * x, 0))
        T.fender(m, x, [(-2.40, 0.98, 0.03), (-2.32, 1.10, 0.0), (-2.08, 1.18, 0.0), (-1.72, 1.17, 0.0), (-1.48, 1.08, 0.0),
                        (-1.28, 0.86, 0.0), (-1.14, 0.62, 0.0)], lambda z: 0.40 + max(0, z + 2.20) * 0.24, 1.06, 0.12, paint)
        T.headlight(m, (x * 0.62, 1.28, -2.34), 0.125, paint)
        m.box((x * 0.62, 1.15, -2.24), (0.06, 0.10, 0.08), dark, "body")
    bind(start, "hood")

    # the cab
    start = len(m.parts)
    rings = [(0.66, 0.74, -1.22, -0.18, 0.10, 0.0), (1.48, 0.78, -1.22, -0.16, 0.12, 0.0), (1.78, 0.78, -1.22, -0.16, 0.13, 0.02),
             (2.20, 0.74, -1.07, -0.17, 0.14, 0.02), (2.32, 0.68, -1.00, -0.20, 0.16, 0.02), (2.39, 0.50, -0.86, -0.32, 0.16, 0.0)]
    m.loft([T.cab_ring(*ring) for ring in rings], [paint, shade(paint, 0.03), paint, light, shade(paint, 0.13)], "body", jitter=0.035)
    for x in (-1, 1):
        T.window(m, [(x * 0.018, 1.80, -1.236), (x * 0.62, 1.80, -1.226), (x * 0.57, 2.17, -1.092), (x * 0.018, 2.17, -1.102)],
                 (0, 0.36, -0.94), 0.022, shade(VOID, 0.12), T.GLASS, "body")
        side = lambda y, z: (x * (0.78 - 0.040 * max(0, y - 1.78) / 0.42), y, z)
        T.window(m, [side(1.79, -1.04), side(1.79, -0.36), side(2.15, -0.36), side(2.17, -0.88)], (x, 0.10, 0), 0.030, dark,
                 T.GLASS, "body")
        T.panel(m, [side(0.74, -0.94), side(0.74, -0.32), side(1.73, -0.32), side(1.73, -1.05), side(1.0, -1.05)], (x, 0, 0),
                shade(paint, 0.04), "body")
        T.beam(m, [(x * 0.797, 1.58, -0.54), (x * 0.797, 1.58, -0.38)], 0.030, 0.030, IRON, "body")
        m.tube([(x * 0.12, 2.18, -1.12), (x * 0.36, 1.86, -1.235)], 0.009, VOID, "body", 3)
        T.mirror(m, x, (x * 0.74, 1.66, -1.10), (x * 1.00, 1.86, -1.22), paint)
        m.box((x * 0.80, 0.60, -0.68), (0.44, 0.05, 0.96), dark, "body")
    T.window(m, [(0.30, 1.84, -0.155), (-0.30, 1.84, -0.155), (-0.30, 2.10, -0.163), (0.30, 2.10, -0.163)], (0, 0, 1), 0.03, dark,
             T.GLASS, "body")
    bind(start, "cab")

    # the bed with its high slats, the spare wheel in front of it
    start = len(m.parts)
    levels = [(1.13, 1.27), (1.278, 1.42), (1.428, 1.57), (1.578, 1.71), (1.78, 1.88), (1.94, 2.04), (2.10, 2.20)]
    T.bed(m, 1.12, -0.05, 2.45, 1.03, levels, (0.55, 1.20, 1.85), WOOD, IRON, shade(IRON, -0.05), 0.075)
    for x in (-1, 1):
        m.box((x * 0.86, 0.74, 2.10), (0.44, 0.50, 0.022), VOID, "body", (4, 0, 0))
        m.box((x * 0.66, 0.90, 2.50), (0.20, 0.10, 0.05), T.TAIL_LAMP, "body")
    bind(start, "bed")
    for i, z in enumerate((-1.85, 1.42)):
        for x, name in ((-1, "l"), (1, "r")):
            bone = "wheel_%s_%d" % (name, i)
            T.wheel(m, (x * (0.90 if i == 0 else 0.98), r, z), x, paint, bone, r)
            if i:
                T.inner_tyre(m, (x * 0.695, r, z), bone, r)
    return m


class Machine(Tank):
    """The tank builder's tools in metres."""

    def __init__(self, bones, main, seed):
        super().__init__((0, 0, 0), (0, 0, 0), main, seed)
        self.bones = {"hull": (None, (0, 0, 0)), **{name: (parent, at) for name, (parent, at) in bones.items()}}

    def crawler(self, x0, x1, front, back, roads, rollers, links, color, rim, pad=0.035):
        """Tracks on both sides: front and back are (z, y, r), roads and rollers lists of them."""
        middle, wide = (x0 + x1) / 2, x1 - x0
        with self.both():
            self.drive_wheel(0, (middle, front[1], front[0]), front[2], wide * 0.8, rim, spokes=6)
            for i, (z, y, r) in enumerate(roads):
                self.roller(1 + i, (middle, y, z), r, wide * 0.8, rim)
            self.drive_wheel(1 + len(roads), (middle, back[1], back[0]), back[2], wide * 0.8, shade(rim, 0.05), teeth=11, spokes=5)
            for i, (z, y, r) in enumerate(rollers):
                self.roller(2 + len(roads) + i, (middle, y, z), r, wide * 0.7, rim)
            self.track([front] + roads + [back] + rollers, x0, x1, links, color, "bars", 0.045, pad, horns=0, covered=False)
            for part in self.parts:
                part.verts = [Vector(v) for v in part.verts]


def bulldozer():
    d = Machine({"engine": ("hull", (0, 0, 0)), "seat": ("hull", (0, 0, 0)), "blade": ("hull", (0, 0.42, 0.35))}, OLIVE, 4)
    green, dark = OLIVE, shade(OLIVE, -0.3)
    roads = [(z, 0.25, 0.17) for z in (-0.68, -0.33, 0.02, 0.37, 0.72)]
    d.crawler(0.68, 1.10, (-1.15, 0.50, 0.36), (1.18, 0.53, 0.39), roads, [(0.45, 0.86, 0.07), (-0.45, 0.86, 0.07)], 34, TRACK,
              shade(STEEL, -0.2))
    # the frame between the tracks
    d.block((0, 0.62, 0.10), (1.16, 0.50, 2.70), dark)
    with d.both():
        d.block((0.89, 0.55, 0.05), (0.20, 0.20, 1.60), shade(green, -0.12))
        for z in (-0.40, 0.42):
            d.block((0.89, 0.74, z), (0.12, 0.26, 0.14), green)
    d.pipe([(0, 0.62, 1.40), (0, 0.62, 1.70)], 0.06, IRON)
    d.block((0, 0.62, 1.74), (0.26, 0.16, 0.10), IRON)
    with d.on("engine"):
        d.shell([(0.86, [(0.40, -1.72), (0.46, -1.60), (0.46, -0.06)]), (1.62, [(0.40, -1.72), (0.46, -1.60), (0.46, -0.06)]),
                 (1.76, [(0.30, -1.66), (0.36, -1.56), (0.36, -0.06)])], green)
        d.block((0, 1.22, -1.735), (0.62, 0.74, 0.03), VOID)
        for i in range(9):
            d.block((-0.28 + i * 0.07, 1.22, -1.76), (0.026, 0.78, 0.04), shade(green, 0.05))
        for y in (0.83, 1.62):
            d.block((0, y, -1.76), (0.72, 0.05, 0.06), shade(green, 0.1))
        with d.both():
            for z in (-1.25, -0.85, -0.45):
                d.block((0.462, 1.34, z), (0.014, 0.42, 0.30), shade(green, -0.10))
                for i in range(5):
                    d.block((0.475, 1.20 + i * 0.07, z), (0.03, 0.026, 0.24), shade(green, 0.10), (0, 0, -20))
            T.headlight(d, (0.52, 1.52, -1.62), 0.10, green)
            d.parts[-1].weights = d.parts[-2].weights = [{"engine": 1.0}] * len(d.parts[-1].verts)
            for part in d.parts[-2:]:
                part.weights = [{"engine": 1.0}] * len(part.verts)
        d.pipe([(0.0, 1.72, -1.02), (0.0, 1.98, -1.02)], 0.085, IRON, 8)
        d.pipe([(0.0, 1.98, -1.02), (0.0, 2.36, -1.02), (0.0, 2.47, -0.95)], 0.042, shade(IRON, -0.1), 7)
        d.lathe((0.0, 1.72, -0.58), (0, 1, 0), [(0, 0.05), (0.12, 0.05), (0.14, 0.11), (0.20, 0.11), (0.24, 0.05)], IRON, 8)
    with d.on("seat"):
        d.block((0, 0.96, 0.66), (1.30, 0.22, 1.44), green)
        with d.both():
            d.block((0.68, 1.16, 0.92), (0.34, 0.26, 0.78), shade(green, 0.04))
            d.block((0.68, 1.31, 0.92), (0.37, 0.035, 0.81), shade(green, 0.12))
        d.block((0, 1.20, 1.22), (0.94, 0.46, 0.30), shade(green, -0.05))
        d.block((0, 1.20, 0.74), (0.48, 0.13, 0.46), SEAT)
        d.block((0, 1.50, 1.00), (0.46, 0.52, 0.11), SEAT, (-8, 0, 0))
        d.slab([(-0.40, 1.06, -0.05), (0.40, 1.06, -0.05), (0.36, 1.74, -0.05), (-0.36, 1.74, -0.05)], (0, 0, 0.10), shade(green, -0.08))
        for x in (-0.22, -0.13, 0.18):
            d.pipe([(x, 1.06, 0.20), (x, 1.42, 0.12)], 0.014, IRON, 4)
            d.lathe((x, 1.42, 0.12), (0, 1, 0), [(0, 0.02), (0.03, 0.032), (0.06, 0.015)], rgb("8d3128"), 6)
        with d.both():
            d.pipe([(0.60, 1.05, 0.02), (0.60, 1.80, 0.08), (0.56, 2.44, 0.28)], 0.036, IRON, 5)
            d.pipe([(0.60, 1.05, 1.34), (0.56, 2.44, 1.28)], 0.036, IRON, 5)
        d.shell([(2.42, [(0.70, 0.08), (0.70, 1.48)]), (2.50, [(0.70, 0.08), (0.70, 1.48)]), (2.58, [(0.56, 0.26), (0.56, 1.30)])], shade(green, 0.06))
    with d.on("blade"):
        # curved like a shell, with a cutting edge
        section = [(-2.36, 0.94), (-2.22, 0.72), (-2.18, 0.46), (-2.26, 0.20), (-2.42, 0.03)]
        backs = [(-2.27, 0.96), (-2.12, 0.74), (-2.08, 0.45), (-2.16, 0.17), (-2.36, 0.02)]
        for k in range(4):
            a, b, c, e = section[k], section[k + 1], backs[k + 1], backs[k]
            d.loft([[(x, a[1], a[0]), (x, b[1], b[0]), (x, c[1], c[0]), (x, e[1], e[0])] for x in (-1.32, -0.44, 0.44, 1.32)],
                   shade(BLADE, (0.06, 0.0, -0.05, 0.03)[k]), "blade")
        d.block((0, 0.065, -2.43), (2.66, 0.13, 0.035), shade(IRON, 0.12), (-32, 0, 0))
        d.rivets([(x, 0.095, -2.44) for x in (-1.15, -0.7, -0.25, 0.25, 0.7, 1.15)], 0.03, (0, 0.5, -0.86), shade(IRON, -0.2))
        with d.both():
            d.block((1.33, 0.50, -2.24), (0.045, 0.96, 0.34), shade(BLADE, -0.12))
            T.beam(d, [(1.20, 0.42, 0.35), (1.20, 0.36, -1.40), (1.12, 0.34, -2.16)], 0.09, 0.15, shade(RUST, 0.02), "blade")
            d.lathe((1.10, 0.42, 0.35), (1, 0, 0), [(0, 0.11), (0.18, 0.11)], IRON, 8)
            d.pipe([(0.60, 1.30, -1.50), (0.72, 0.72, -2.14)], 0.045, shade(STEEL, 0.15), 6)
            d.pipe([(0.60, 1.30, -1.50), (0.655, 1.04, -1.79)], 0.07, green, 7)
    return d


def crane():
    c = Machine({"turret": ("hull", (0, 1.00, 0)), "gantry": ("turret", (0, 1.00, 0)), "boom": ("turret", (0, 1.50, -1.35))}, MOSS, 6)
    moss, dark = MOSS, shade(RUST, -0.25)
    roads = [(z, 0.22, 0.15) for z in (-0.95, -0.57, -0.19, 0.19, 0.57, 0.95)]
    c.crawler(0.86, 1.36, (-1.36, 0.47, 0.34), (1.36, 0.47, 0.34), roads, [(0.5, 0.80, 0.07), (-0.5, 0.80, 0.07)], 36, TRACK_RUST, RUST,
              0.045)
    c.block((0, 0.62, 0), (1.76, 0.36, 1.90), dark)
    with c.both():
        c.block((1.10, 0.50, 0), (0.24, 0.24, 2.0), RUST)
    c.lathe((0, 0.78, 0), (0, 1, 0), [(0, 0.78), (0.14, 0.78), (0.14, 0.62), (0.22, 0.62)], [RUST, dark, dark], 14)
    with c.on("turret"):
        c.block((0, 1.09, 0.30), (2.36, 0.20, 3.10), dark)
        c.shell([(1.18, [(0.52, -0.55), (1.18, -0.55), (1.18, 1.62), (0.95, 1.86)]), (2.25, [(0.52, -0.55), (1.18, -0.55), (1.18, 1.62), (0.95, 1.86)]),
                 (2.58, [(0.42, -0.35), (0.92, -0.35), (0.92, 1.50), (0.80, 1.66)])], moss)
        # the driver's cabin at the right front corner
        cab = [[(0.34, y, z0), (1.18, y, z0), (1.18, y, -0.50), (0.34, y, -0.50)] for y, z0 in ((1.18, -1.42), (1.86, -1.52), (2.46, -1.26))]
        c.loft(cab, [moss, shade(moss, 0.05)], "turret")
        c.block((0.76, 2.50, -0.86), (0.92, 0.07, 0.94), shade(moss, 0.12))
        T.window(c, [(0.41, 1.90, -1.507), (1.11, 1.90, -1.507), (1.11, 2.40, -1.292), (0.41, 2.40, -1.292)], (0, 0.40, -0.92), 0.04, dark, GLASS, "turret")
        T.window(c, [(0.41, 1.28, -1.436), (1.11, 1.28, -1.436), (1.11, 1.78, -1.508), (0.41, 1.78, -1.508)], (0, -0.14, -0.99), 0.05, moss, shade(GLASS, -0.2), "turret")
        T.window(c, [(1.18, 1.86, -1.38), (1.18, 1.86, -0.62), (1.18, 2.38, -0.62), (1.18, 2.38, -1.22)], (1, 0, 0), 0.04, dark, GLASS, "turret")
        T.window(c, [(0.34, 2.38, -1.22), (0.34, 2.38, -0.62), (0.34, 1.86, -0.62), (0.34, 1.86, -1.38)], (-1, 0, 0), 0.04, dark, GLASS, "turret")
        with c.both():
            for k in range(8):
                c.block((1.185, 1.48 + k * 0.07, 1.12), (0.035, 0.028, 0.66), shade(moss, 0.12), (0, 0, -18))
            c.block((1.185, 1.72, 0.26), (0.016, 0.86, 0.70), shade(moss, -0.08))
            for spot in ((1.186, 1.30, 0.80, 0.30, 0.18), (1.186, 2.02, -0.24, 0.26, 0.24)):
                c.block(spot[:3], (0.010, spot[4], spot[3]), RUST_LIGHT, (12, 0, 0))
            c.block((0.20, 1.40, -1.15), (0.10, 0.62, 0.66), RUST, taper=(1, 0.5))  # the boom's bearings
        c.pipe([(-0.74, 2.50, 1.20), (-0.74, 2.86, 1.20), (-0.74, 2.94, 1.32)], 0.06, IRON, 7)
        c.lathe((-0.34, 1.86, -0.62), (1, 0, 0), [(0, 0.26), (0.05, 0.26), (0.05, 0.17), (0.40, 0.17), (0.40, 0.26), (0.45, 0.26)], [RUST, RUST, IRON, RUST, RUST], 10)
        c.block((0.98, 1.24, -1.50), (0.12, 0.12, 0.05), LAMP)
    with c.on("gantry"):
        with c.both():
            T.beam(c, [(0.36, 2.52, 0.25), (0.26, 3.34, 0.95)], 0.09, 0.09, RUST, "gantry")
            T.beam(c, [(0.36, 2.52, 1.45), (0.26, 3.34, 0.95)], 0.09, 0.09, RUST, "gantry")
        T.beam(c, [(-0.30, 2.92, 0.62), (0.30, 2.92, 0.62)], 0.07, 0.07, dark, "gantry")
        c.lathe((-0.34, 3.36, 0.95), (1, 0, 0), [(0, 0.13), (0.68, 0.13)], IRON, 8)
        for x in (-0.18, 0.12):
            c.lathe((x, 3.36, 0.95), (1, 0, 0), [(0, 0.19), (0.06, 0.19)], RUST_LIGHT, 9)
    with c.on("boom"):
        lattice(c)
    return c


def lattice(c):
    """Four girders with braces; thin at the foot and at the tip, where the pulley is."""
    y0, z0 = 1.50, -1.35
    wide = lambda k: 0.10 + 0.20 * min(1, k / 0.22, (1 - k) / 0.30 + 0.30)
    at = lambda k, x, y: (x * wide(k), y0 + y * wide(k), z0 - k * BOOM)
    stops = [0.0, 0.22, 0.70, 1.0]
    for x in (-1, 1):
        for y in (-1, 1):
            T.beam(c, [at(k, x, y) for k in stops], 0.07, 0.07, RUST, "boom")
    count = 13
    for i in range(count):
        a, b = 0.05 + 0.90 * i / count, 0.05 + 0.90 * (i + 1) / count
        s = 1 if i % 2 else -1
        for p, q in ((at(a, s, 1), at(b, -s, 1)), (at(a, s, -1), at(b, -s, -1)), (at(a, 1, s), at(b, 1, -s)), (at(a, -1, s), at(b, -1, -s))):
            c.tube([p, q], 0.024, RUST_LIGHT if i % 3 else shade(RUST, -0.1), "boom", 4)
    tip = z0 - BOOM
    for x in (-0.13, 0.13):
        c.slab([(x, y0 - 0.16, tip + 0.20), (x, y0 + 0.16, tip + 0.20), (x, y0 + 0.14, tip - 0.14), (x, y0 - 0.14, tip - 0.14)], (0.03, 0, 0), RUST)
    c.lathe((-0.10, y0, tip), (1, 0, 0), [(0, 0.24), (0.05, 0.19), (0.15, 0.19), (0.20, 0.24)], [IRON, shade(IRON, -0.2), IRON], 12)
    c.lathe((-0.26, y0, z0), (1, 0, 0), [(0, 0.10), (0.52, 0.10)], IRON, 8)


def crane_grab():
    """Hangs from (0, 0, 0): a pulley block, the head and five claws."""
    g = Model({"body": (None, (0, 0, 0))}, 9)
    for x in (-0.09, 0.09):
        T.plate(g, [(x, 0.06, -0.10), (x, 0.06, 0.10), (x, -0.16, 0.17), (x, -0.36, 0.08), (x, -0.36, -0.08), (x, -0.16, -0.17)], 0.03,
                (x, 0, 0), RUST, "body")
    T.lathe(g, (-0.06, -0.12, 0), 1, [(0, 0.14), (0.12, 0.14)], 10, lambda band, i: IRON, "body")
    g.tube([(0, -0.34, 0), (0, -0.50, 0)], [0.06, 0.10], IRON, "body", 7)
    ring = lambda y, r: [(math.cos(math.tau * (i + 0.5) / 10) * r, y, math.sin(math.tau * (i + 0.5) / 10) * r) for i in range(10)]
    g.loft([ring(-0.62, 0.22), ring(-0.50, 0.22), ring(-0.46, 0.14)], [RUST, RUST_LIGHT], "body")
    g.loft([ring(-1.02, 0.10), ring(-0.60, 0.10)], shade(STEEL, 0.05), "body")
    g.loft([ring(-1.16, 0.22), ring(-1.12, 0.30), ring(-1.02, 0.30), ring(-0.96, 0.16)], [RUST, RUST, RUST_LIGHT], "body")
    for i in range(5):
        a = math.tau * i / 5
        out, side = Vector((math.sin(a), 0, -math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
        bone = "claw_%d" % i
        hinge = out * 0.30 + Vector((0, -1.07, 0))
        g.bones[bone] = ("body", tuple(hinge))
        spot = lambda r, y, s=0.0: out * r + side * s + Vector((0, y, 0))
        # the bent finger with a sharp end
        path = [(0.26, -1.07, 0.075, 0.10), (0.62, -1.00, 0.070, 0.11), (0.84, -1.16, 0.065, 0.11), (0.92, -1.44, 0.055, 0.09), (0.84, -1.74, 0.018, 0.03)]
        rings = []
        for k, (r, y, wide, deep) in enumerate(path):
            b, e = path[max(k - 1, 0)], path[min(k + 1, len(path) - 1)]
            along = Vector((e[0] - b[0], e[1] - b[1])).normalized()
            n = Vector((-along.y, along.x)) * deep / 2
            rings.append([spot(r + n.x, y + n.y, wide), spot(r + n.x, y + n.y, -wide), spot(r - n.x, y - n.y, -wide), spot(r - n.x, y - n.y, wide)])
        g.loft(rings, [RUST, RUST_LIGHT, RUST, shade(IRON, 0.1)], bone)
        g.tube([spot(0.30, -1.07, -0.11), spot(0.30, -1.07, 0.11)], 0.055, IRON, bone, 7)
        g.tube([spot(0.17, -0.58), spot(0.28, -0.78)], 0.055, RUST, "body", 6)
        g.tube([spot(0.28, -0.78), spot(0.40, -0.98)], 0.034, shade(STEEL, 0.25), "body", 6)
    return g


def scrap_container():
    m = Model({}, 12)
    long, wide, high, low = 1.70, 0.88, 1.38, 0.24
    wall = 0.05
    m.box((0, low + 0.03, 0), (2 * wide - 0.04, 0.06, 2 * long - 0.04), shade(MOSS, -0.4), "")
    for x in (-1, 1):
        m.box((x * (wide - wall / 2), (low + high) / 2, 0), (wall, high - low, 2 * long), MOSS, "")
        m.box((x * wide, high, 0), (0.12, 0.10, 2 * long + 0.10), RUST, "")
        m.box((x * wide, low + 0.03, 0), (0.09, 0.12, 2 * long + 0.04), RUST, "")
        for i in range(6):
            m.box((x * (wide + 0.025), (low + high) / 2, -long + 0.12 + (2 * long - 0.24) * i / 5), (0.06, high - low, 0.08), shade(MOSS, -0.08) if i % 5 else RUST, "")
        for i, (z, y, a, b) in enumerate(((-1.1, 0.62, 0.40, 0.30), (0.35, 0.95, 0.46, 0.22), (1.05, 0.56, 0.36, 0.26))):
            m.box((x * (wide + 0.001), y, z), (0.012, b, a), RUST_LIGHT if i % 2 else RUST, "", (14 * (i - 1), 0, 0))
        for z in (-0.95, 0.95):  # eyes for the hooks
            m.box((x * (wide + 0.04), high - 0.10, z), (0.05, 0.34, 0.12), shade(RUST, -0.15), "")
            m.tube([(x * (wide + 0.04), high + 0.06, z - 0.07), (x * (wide + 0.04), high + 0.20, z), (x * (wide + 0.04), high + 0.06, z + 0.07)], 0.022, RUST, "", 5)
        for z in (-long + 0.35, long - 0.35):
            T.lathe(m, (x * (wide - 0.20), 0.13, z), x, [(0, 0.13), (0.12, 0.13)], 9, lambda band, i: shade(IRON, -0.2), "")
    for z in (-1, 1):
        m.box((0, (low + high) / 2, z * (long - wall / 2)), (2 * wide - 2 * wall, high - low, wall), shade(MOSS, 0.04), "")
        m.box((0, high, z * long), (2 * wide - 0.10, 0.10, 0.12), RUST, "")
        for x in (-0.45, 0.0, 0.45):
            m.box((x, (low + high) / 2, z * (long + 0.02)), (0.08, high - low, 0.06), shade(MOSS, -0.08), "")
        m.box((0.20, 0.80, z * (long + 0.002)), (0.44, 0.34, 0.012), RUST, "", (0, 0, 20))
    return m


def main():
    for name, model in (("work_truck", work_truck()), ("crane_grab", crane_grab()), ("scrap_container", scrap_container())):
        write_glb(os.path.join(OUT, name + ".glb"), name, T.bake(model), model.bones or None)
    bulldozer().save("bulldozer", 1.0)
    crane().save("crane", 1.0)


if __name__ == "__main__":
    main()
