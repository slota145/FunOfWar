"""Builds the mortars, flamethrowers, mines and detonators of both sides from docs/references/support_weapons.jpg.

    blender -b --python-exit-code 1 -P tools/blender/support_weapons.py

How the parts fit:
- mortar_stand stands on y = 0 facing -z; mortar_tube (origin at its ball, muzzle to -z) goes to MORTAR_BALL,
  turned up by MORTAR_ANGLE degrees around x. mortar_shell flies nose to -z and fits the tube.
- flamethrower_pack has its origin in the middle of the frame that lies on the back, tanks to +z: on the soldier's
  chest it goes about (0, 1.03, 0.175) above the ground. flamethrower_nozzle is held like a gun, the grip at the origin.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Matrix, Vector  # noqa: E402

from shapes import low_poly_faces, oval, rgb, shade, write_glb  # noqa: E402
from soldier import BRASS, GUNMETAL, LEATHER, OUT, STEEL  # noqa: E402
from weapons import COPPER, CRATE  # noqa: E402
from weapons_extra import DARK, Drawn, OLIVE  # noqa: E402

MORTAR_BALL = Vector((0, 0.100, 0))
MORTAR_ANGLE = 57.0
RUBBER = rgb("3b3835")


class Look:
    """What sets the two sides apart: ours is rounder and green, theirs angular and grey-blue."""

    def __init__(self, prefix, paint, trim, strap, grip, wood, tip, sides):
        self.prefix, self.paint, self.trim, self.strap, self.grip = prefix, paint, trim, strap, grip
        self.wood, self.tip, self.sides = wood, tip, sides


OURS = Look("", OLIVE, shade(OLIVE, -0.16), LEATHER, rgb("8a5433"), CRATE, BRASS, 12)
THEIRS = Look("enemy_", rgb("5b6875"), rgb("4c4743"), rgb("45403c"), rgb("45403c"), rgb("565b61"), rgb("807766"), 8)


def upright(m, rings, color, sides, x=0.0, z=0.0, **kw):
    """Turned around a standing axis: rings of (y, radius)."""
    m.loft([oval(y, r, r, x, z, sides) for y, r in rings], color, "", **kw)


def mortar_tube(look):
    m = Drawn((0, 0), 1.0)
    n = look.sides - 2 if look.prefix else 10
    paint, trim = look.paint, look.trim
    m.turned([(-0.030, 0.012), (-0.016, 0.027), (0.012, 0.027), (0.035, 0.018), (0.055, 0.020)], 0, GUNMETAL, 7)
    m.turned([(0.040, 0.030), (0.058, 0.058), (0.128, 0.064), (0.136, 0.054)], 0,
             [trim, shade(trim, 0.05), shade(trim, 0.12)], n)
    m.turned([(0.130, 0.052), (0.420, 0.052), (0.800, 0.052)], 0, paint, n, jitter=0.07)
    m.muzzle([(0.768, 0.054), (0.772, 0.062), (0.830, 0.062)], 0, [shade(trim, 0.05), trim if look.prefix else shade(paint, 0.05)],
             0.045, n)
    return m


def mortar_stand(look):
    m = Drawn((0, 0), 1.0)
    paint, trim = look.paint, look.trim
    # the base plate: a tray with a raised rim, spades under it and a socket on top
    lean = Matrix.Rotation(math.radians(7), 3, "X")
    tray = [(-0.115, -0.165), (0.115, -0.165), (0.180, -0.100), (0.180, 0.085), (0.120, 0.155), (-0.120, 0.155),
            (-0.180, 0.085), (-0.180, -0.100)]
    level = lambda k, y: [Vector((0, 0.052, 0)) + lean @ Vector((x * k, y, z * k)) for x, z in tray]
    m.loft([level(0.93, -0.012), level(1.0, 0.0), level(1.0, 0.012), level(0.90, 0.014), level(0.86, 0.002)],
           [shade(paint, -0.2), paint, shade(paint, 0.12), shade(paint, -0.12)], "", jitter=0.03)
    m.add([p for p in level(0.86, 0.0024)], [tuple(reversed(range(8)))], shade(paint, -0.03), "", jitter=0.0)
    for z in (-0.120, 0.105):
        top = 0.052 + math.sin(math.radians(7)) * -z
        m.loft([[(-0.13, top, z - 0.010), (0.13, top, z - 0.010), (0.13, top, z + 0.010), (-0.13, top, z + 0.010)],
                [(-0.09, 0, z - 0.004), (0.09, 0, z - 0.004), (0.09, 0, z + 0.004), (-0.09, 0, z + 0.004)]], shade(paint, -0.25), "")
    m.loft([[Vector((0, 0.054, 0)) + lean @ p for p in oval(y, r, r, sides=8)] for y, r in
            ((0.0, 0.074), (0.012, 0.070), (0.014, 0.046), (0.040, 0.040))], [trim, shade(trim, 0.1), GUNMETAL], "")
    # the clamp around the tube, square to it
    along = Vector((0, math.sin(math.radians(MORTAR_ANGLE)), -math.cos(math.radians(MORTAR_ANGLE))))
    down = Vector((0, -along.z, along.y)) * -1.0
    center = MORTAR_BALL + along * 0.530
    n = look.sides - 2 if look.prefix else 10
    # rings of the clamp: outside, front edge, inside, back edge
    loop = []
    for r, s in ((0.0660, -0.036), (0.0660, 0.036), (0.0535, 0.036), (0.0535, -0.036)):
        loop.append([center + along * s + Vector((1, 0, 0)) * r * math.cos(math.tau * (i + 0.5) / n)
                     + down * r * math.sin(math.tau * (i + 0.5) / n) for i in range(n)])
    verts = [p for ring in loop for p in ring]
    faces = [(k * n + i, k * n + (i + 1) % n, (k + 1) % 4 * n + (i + 1) % n, (k + 1) % 4 * n + i)
             for k in range(4) for i in range(n)]
    m.add([p - center for p in verts], faces, trim, "")
    m.parts[-1].verts = [p + center for p in m.parts[-1].verts]
    m.tube([center - down * 0.060, center - down * 0.096], 0.010, STEEL, "", 6)
    m.tube([center - down * 0.092, center - down * 0.120], 0.024, GUNMETAL, "", 7)
    block = center + down * 0.080
    m.tube([block - along * 0.055, block + along * 0.040], [(0.040, 0.020), (0.030, 0.020)], paint, "", 4)
    cross = center + down * 0.108
    m.tube([cross - Vector((0.062, 0, 0)), cross + Vector((0.062, 0, 0))], 0.021, paint, "", 8)
    for x in (-1, 1):
        m.tube([cross + Vector((0.050 * x, 0, 0)), cross + Vector((0.074 * x, 0, 0))], 0.029, shade(trim, 0.08), "", 7)
    # the bipod: a post, a joint, two legs with round feet and spikes, a brace
    joint = cross + Vector((0, -0.130, -0.040))
    m.tube([cross, joint], 0.0165, STEEL, "", 6)
    m.tube([joint + Vector((0, 0.050, 0.015)), joint + Vector((0, -0.010, 0))], 0.026, trim, "", 7)
    m.tube([joint - Vector((0.036, 0, 0)), joint + Vector((0.036, 0, 0))], 0.026, paint, "", 7)
    for x in (-1, 1):
        start, foot = joint + Vector((0.022 * x, -0.005, 0)), Vector((0.175 * x, 0.032, joint.z - 0.120))
        middle = start.lerp(foot, 0.58)
        m.tube([start, middle], [0.018, 0.0175], paint, "", 6)
        m.tube([middle - (foot - start) * 0.05, middle + (foot - start) * 0.03], 0.0225, trim, "", 6)
        m.tube([middle, foot], 0.0125, shade(paint, 0.1), "", 5)
        m.tube([foot + Vector((0, 0.010, 0)), foot + Vector((0, -0.004, 0))], [0.030, 0.038], paint, "", 8)
        m.tube([foot + Vector((0, -0.003, 0)), foot + Vector((0, -0.032, 0))], [0.018, 0.003], trim, "", 6)
        m.tube([joint + Vector((0, -0.125, -0.035)), start.lerp(foot, 0.42)], 0.0075, STEEL, "", 4)
    m.tube([joint, joint + Vector((0, -0.155, -0.043))], 0.012, trim, "", 6)
    return m


def mortar_shell(look):
    m = Drawn((780, 615), 0.00080)
    paint, n = look.paint, 8 if look.prefix else 10
    m.turned([(626, 13), (636, 18), (712, 20), (762, 36), (816, 47)], 615, paint, n, jitter=0.06)
    band = shade(look.trim, 0.05) if look.prefix else shade(paint, -0.3)
    m.turned([(815, 47), (817, 50), (828, 50), (830, 47), (836, 47), (838, 50), (849, 50), (851, 47)], 615,
             [band, band, band, paint, band, band, band], n)
    m.turned([(850, 47), (880, 44), (906, 31)], 615, paint, n, jitter=0.06)
    if look.prefix:
        m.turned([(904, 31), (906, 34), (934, 20), (954, 7)], 615, [look.tip, look.tip, look.trim], n)
    else:
        m.turned([(904, 26), (906, 29), (924, 25), (926, 19), (940, 18), (942, 13), (954, 12)], 615, look.tip, 8)
    fin = [(606, 14), (606, 47), (654, 47), (686, 18), (640, 14)]
    for i in range(6):
        a = math.tau * (i + 0.5) / 6
        out = Vector((math.cos(a), math.sin(a), 0))
        thin = Vector((-out.y, out.x, 0)) * 0.0022
        m.loft([[m.at(px, 615) + out * r * m.k + thin * s for px, r in fin] for s in (-1, 1)],
               look.trim if look.prefix else shade(paint, 0.05), "")
    for i in range(6):
        a = math.tau * i / 6
        out = Vector((math.cos(a), math.sin(a), 0))
        up = Vector((-out.y, out.x, 0))
        middle = m.at(700, 615) + out * (19.5 * math.cos(math.pi / n) * m.k + 0.0014)
        m.add([middle + (up * math.sin(t) + Vector((0, 0, 1)) * math.cos(t)) * 0.0032
               for t in (math.tau * j / 5 for j in range(5))], [tuple(range(5))], DARK, "", jitter=0.0)
    return m


def flamethrower_pack(look):
    m = Drawn((0, 0), 1.0)
    paint, trim, strap = look.paint, look.trim, look.strap
    # the frame: a plate with cut corners, side rails and a carrying handle
    plate = [(-0.120, -0.245), (0.120, -0.245), (0.145, -0.215), (0.145, 0.205), (0.110, 0.245), (-0.110, 0.245),
             (-0.145, 0.205), (-0.145, -0.215)]
    m.loft([[(x * k, y * k, z) for x, y in plate] for z, k in ((0.004, 0.98), (0.032, 1.0))],
           shade(paint, -0.12), "")
    for x in (-1, 1):
        m.box((0.145 * x, 0, 0.022), (0.022, 0.470, 0.036), shade(paint, 0.03), "")
    m.rod([(-0.018, -0.236, -0.055), (-0.018, -0.292, -0.045), (-0.018, -0.292, 0.045), (-0.018, -0.236, 0.055)], 0.010, paint, 4)
    # two tanks, held by straps, joined at the top
    dome = [(-0.238, 0.036), (-0.185, 0.078), (0.150, 0.078), (0.196, 0.060), (0.216, 0.030)]
    n = 8
    for x in (-1, 1):
        upright(m, dome, paint, n, 0.082 * x, 0.112, jitter=0.06)
        for y in (-0.110, 0.095):
            upright(m, [(y - 0.017, 0.084), (y + 0.017, 0.084)], strap, n, 0.082 * x, 0.112)
        upright(m, [(0.206, 0.034), (0.236, 0.034)], strap if not look.prefix else trim, 6, 0.082 * x, 0.112)
        upright(m, [(-0.258, 0.017), (-0.232, 0.022)], trim, 5, 0.082 * x, 0.112)
    pipe = [(-0.082, 0.232), (-0.082, 0.270), (-0.050, 0.288), (0.050, 0.288), (0.082, 0.270), (0.082, 0.232)]
    m.tube([(x, y, 0.112) for x, y in pipe], 0.0115, trim if look.prefix else shade(paint, -0.1), "", 5)
    # shoulder straps around the wearer's chest
    for x in (-1, 1):
        path = [(0.100, 0.200, 0.004), (0.122, 0.252, -0.120), (0.126, 0.246, -0.250), (0.126, 0.150, -0.366),
                (0.126, 0.020, -0.376), (0.150, -0.090, -0.350), (0.222, -0.170, -0.190), (0.120, -0.205, 0.006)]
        out = [(0, 1, 0), (0, 1, 0.1), (0, 1, -0.5), (0, 0.4, -1), (0.1, 0, -1), (0.4, 0, -1), (1, 0, -0.1), (0.4, 0, 1)]
        m.ribbon([(px * x, y, z) for px, y, z in path], [(ox * x, oy, oz) for ox, oy, oz in out], 0.040, 0.006, strap, "")
        m.box((0.126 * x, 0.060, -0.380), (0.052, 0.040, 0.010), STEEL, "")
    # the hose leaves the bottom valve and swings to the right side
    m.tube([(0.082, -0.250, 0.112), (0.118, -0.262, 0.104)], 0.024, trim, "", 5)
    m.tube([(0.105, -0.258, 0.108), (0.170, -0.302, 0.080), (0.245, -0.330, -0.010), (0.282, -0.315, -0.080)],
           0.0160, RUBBER, "", 6, jitter=0.03)
    m.tube([(0.274, -0.319, -0.062), (0.288, -0.312, -0.095)], 0.021, STEEL, "", 6)
    return m


def flamethrower_nozzle(look):
    m = Drawn((1402, 584), 0.00190)
    paint, trim, n = look.paint, look.trim, 8
    axis = 545
    m.slab([(1354, 536), (1364, 526), (1458, 526), (1458, 562), (1364, 564), (1354, 556)], 0.052, paint, 0.008)
    m.slab([(1374, 530), (1378, 516), (1390, 514), (1406, 530)], 0.020, shade(paint, 0.08), 0)
    m.turned([(1338, 11), (1360, 11)], axis, STEEL, 7)
    m.turned([(1450, 12.5), (1606, 12.5)], axis, shade(paint, -0.08), n)
    m.turned([(1526, 16), (1562, 16)], axis, paint, n)
    m.turned([(1586, 17), (1602, 17)], axis, shade(trim, 0.05), n)
    m.turned([(1600, 21), (1618, 27), (1676, 15)], axis, [shade(paint, 0.08), paint], n)
    m.muzzle([(1674, 12), (1693, 12)], axis, look.tip, 7, 7)
    # the igniter's little pipe under the barrel
    m.rod([(1458, 560), (1520, 566), (1600, 564)], 0.0065, STEEL, 5)
    m.slab([(1368, 560), (1408, 560), (1396, 598), (1390, 640), (1376, 646), (1354, 634), (1364, 598)], 0.040, look.grip, 0.007,
           puff=(1380, 602), edge=0.05)
    m.slab([(1530, 556), (1558, 556), (1552, 590), (1550, 630), (1538, 634), (1520, 624), (1528, 590)], 0.038, look.grip, 0.007,
           puff=(1539, 594), edge=0.05)
    m.guard([(1404, 562), (1412, 586), (1430, 591), (1444, 583), (1448, 562)], GUNMETAL, [(1424, 562), (1420, 580)])
    m.rod([(1342, 545), (1318, 549, 0.002), (1298, 566, 0.006), (1284, 592, 0.012), (1277, 622, 0.018)], 0.0155, RUBBER, 7, jitter=0.03)
    m.turned([(1330, 13), (1345, 13)], axis, trim, 7)
    m.rod([(1280, 611, 0.016), (1275, 632, 0.020)], 0.020, STEEL, 7)
    return m


def mine(look):
    m = Drawn((0, 0), 1.0)
    paint, trim, n = look.paint, look.trim, 14 if not look.prefix else 12
    low = trim if look.prefix else shade(paint, -0.15)
    upright(m, [(0.0, 0.160), (0.004, 0.168), (0.018, 0.168), (0.022, 0.157), (0.066, 0.157), (0.086, 0.122)],
            [low, low, shade(low, 0.1), paint, shade(paint, 0.05)], n, jitter=0.06)
    upright(m, [(0.080, 0.110), (0.094, 0.110), (0.102, 0.098)], [low, shade(paint, 0.03)], n)
    upright(m, [(0.096, 0.080), (0.110, 0.076)], shade(paint, -0.02), n)
    upright(m, [(0.106, 0.050), (0.128, 0.047), (0.132, 0.042)], [trim, shade(trim, 0.12)], 9)
    m.tube([(-0.050, 0.046, 0.150), (-0.050, 0.040, 0.198), (0.050, 0.040, 0.198), (0.050, 0.046, 0.150)], 0.0085, STEEL if look.prefix else shade(paint, 0.1),
           "", 6)
    for x in (-1, 1):
        m.box((0.050 * x, 0.046, 0.156), (0.030, 0.034, 0.022), trim, "")
    for i in range(3):
        a = math.tau * (i + 0.25) / 3
        m.tube([(0.092 * math.cos(a), 0.098, 0.092 * math.sin(a)), (0.092 * math.cos(a), 0.107, 0.092 * math.sin(a))], 0.008, STEEL, "", 6)
    return m


def detonator_box(look):
    """0.35 x 0.27 x 0.28 m, the plunger pulled up to 0.45 m."""
    m = Drawn((0, 0), 1.0)
    wood, iron = look.wood, GUNMETAL if not look.prefix else rgb("525a63")
    m.box((0, 0.130, 0), (0.322, 0.240, 0.252), shade(wood, -0.55), "")
    # three boards on every side: flat strips with a dark core showing between them
    for i in range(3):
        y = 0.065 + i * 0.070
        for s in (-1, 1):
            k = 0.0325
            m.add([(x * 0.150, y + t * k, 0.1290 * s) for x, t in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [(0, 1, 2, 3)],
                  shade(wood, (0.0, -0.09, 0.05)[(i + s) % 3]), "")
            m.add([(0.1640 * s, y + t * k, z * 0.115) for z, t in ((-1, -1), (1, -1), (1, 1), (-1, 1))], [(0, 1, 2, 3)],
                  shade(wood, (-0.05, 0.04, -0.08)[(i + s) % 3]), "")
    frame = shade(wood, 0.07)
    for x in (-1, 1):
        for z in (-1, 1):
            m.box((0.152 * x, 0.130, 0.119 * z), (0.038, 0.250, 0.034), frame, "")
        m.box((0.158 * x, 0.016, 0), (0.026, 0.032, 0.206), frame, "")
    for z in (-1, 1):
        m.box((0, 0.016, 0.124 * z), (0.270, 0.032, 0.024), frame, "")
    for i in range(3):
        m.box((0, 0.254, -0.089 + i * 0.089), (0.346, 0.026, 0.086), shade(wood, (0.10, 0.02, 0.13)[i]), "")
    # iron on the corners
    for x in (-1, 1):
        for z in (-1, 1):
            for y in (0.032, 0.238):
                m.box((0.150 * x, y, 0.117 * z), (0.060, 0.068, 0.056), iron, "")
                for flat in ([(0.150 * x + 0.009 * math.cos(math.tau * j / 6), y + 0.009 * math.sin(math.tau * j / 6), 0.1462 * z)
                              for j in range(6)],
                             [(0.1812 * x, y + 0.009 * math.sin(math.tau * j / 6), 0.117 * z + 0.009 * math.cos(math.tau * j / 6))
                              for j in range(6)]):
                    m.add(flat, [tuple(range(6))], shade(STEEL, 0.1), "", jitter=0.0)
    # the plunger
    m.box((0, 0.273, 0), (0.070, 0.014, 0.070), iron, "", taper=(0.85, 0.85))
    m.tube([(0, 0.276, 0), (0, 0.292, 0)], 0.022, iron, "", 7)
    m.tube([(0, 0.285, 0), (0, 0.425, 0)], 0.0125, STEEL, "", 7)
    m.box((0, 0.430, 0), (0.054, 0.040, 0.042), iron, "")
    m.tube([(0, 0.395, 0), (0, 0.412, 0)], 0.019, iron, "", 7)
    for x in (-1, 1):
        m.tube([(0.024 * x, 0.430, 0), (0.105 * x, 0.430, 0), (0.112 * x, 0.430, 0)], [0.0135, 0.021, 0.018], look.grip, "", 6,
               jitter=0.08)
    # the reel of wire and its lead
    reel = Vector((0.098, 0.318, 0.040))
    for z in (-0.030, 0.030):
        m.tube([reel + Vector((0, 0, z - 0.004)), reel + Vector((0, 0, z + 0.004))], 0.044, STEEL if look.prefix else iron, "", 8)
    m.tube([reel - Vector((0, 0, 0.028)), reel, reel + Vector((0, 0, 0.028))],
           [0.030, 0.034, 0.030], COPPER if not look.prefix else rgb("8a5a42"), "", 8)
    m.tube([reel - Vector((0, 0, 0.044)), reel + Vector((0, 0, 0.044))], 0.009, DARK, "", 5)
    for z in (-0.040, 0.040):
        m.box(reel + Vector((0, -0.028, z)), (0.018, 0.060, 0.006), iron, "")
    m.tube([(-0.105, 0.264, 0.030), (-0.105, 0.288, 0.030)], 0.017, iron, "", 7)
    m.tube([(-0.105, 0.284, 0.030), (-0.098, 0.318, 0.036), (-0.060, 0.334, 0.046), (0.010, 0.312, 0.052), (0.070, 0.300, 0.046)],
           0.0060, RUBBER, "", 4)
    return m


def main():
    for look in (OURS, THEIRS):
        for build in (mortar_tube, mortar_stand, mortar_shell, flamethrower_pack, flamethrower_nozzle, mine, detonator_box):
            name = look.prefix + build.__name__
            write_glb(os.path.join(OUT, name + ".glb"), name, low_poly_faces(build(look)))


if __name__ == "__main__":
    main()
