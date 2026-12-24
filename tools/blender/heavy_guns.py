"""Builds the heavy guns of both sides and their shell, after docs/references/{heavy_gun,enemy_heavy_gun}.jpg.

    blender -b --python-exit-code 1 -P tools/blender/heavy_guns.py

A gun stands on y = 0 with its pedestal in the middle and points at -z. Bones: base (the cross on the ground),
mount (turns around y: cradle cheeks, shield, seats, wheels), barrel (at the trunnions; pitch it by -3 to 80 degrees around
x), tube (child of barrel; for the recoil slide it by up to 0.45 along z). The breech opens at BREECH,
the muzzle is at MUZZLE (both on the tube's axis, at rest). The shells lie along -z like the one in weapons.py.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, oval, rgb, shade, write_glb  # noqa: E402
from soldier import BRASS, GUNMETAL, OUT, STEEL  # noqa: E402
from trucks import DARK, GREY, OLIVE, bake, beam, plate, stud  # noqa: E402
from weapons import COPPER  # noqa: E402

IRON = rgb("4a4b4c")
GEAR = rgb("80673a")
TRUNNION = Vector((0, 1.69, 0.60))
AXIS = 1.71  # the tube's height
BREECH = (0, AXIS, 1.09)
MUZZLE = (0, AXIS, -3.65)
BONES = {"base": (None, (0, 0, 0)), "mount": ("base", (0, 0.83, 0)), "barrel": ("mount", tuple(TRUNNION)),
         "tube": ("barrel", (0, AXIS, 0.60))}


# --- parts ------------------------------------------------------------------------------------------------


def side_plate(m, x, thick, outline, color, bone):
    """A plate standing along the gun: outline of (z, y), centred on x."""
    m.loft([[(x + d, y, z) for z, y in outline] for d in (-thick / 2, thick / 2)], color, bone)


def handwheel(m, at, side, radius, color, bone):
    """A rim with four spokes on a short axle, turning around x."""
    x, y, z = at
    n = 12
    ring = lambda dx, r: [(x + dx, y + r * math.sin(math.tau * i / n), z + r * math.cos(math.tau * i / n)) for i in range(n)]
    rings = [ring(-0.014, radius), ring(0.014, radius), ring(0, radius - 0.030)]
    verts = [p for part in rings for p in part]
    faces = [(r * n + i, r * n + (i + 1) % n, ((r + 1) % 3) * n + (i + 1) % n, ((r + 1) % 3) * n + i)
             for r in range(3) for i in range(n)]
    m.add(verts, faces, color, bone)
    for a in (0.5, 0.5 + math.pi / 2):
        dy, dz = math.sin(a) * (radius - 0.01), math.cos(a) * (radius - 0.01)
        beam(m, [(x, y - dy, z - dz), (x, y + dy, z + dz)], 0.016, 0.024, color, bone)
    m.tube([(x - side * 0.18, y, z), (x + side * 0.03, y, z)], 0.026, shade(color, 0.1), bone, 6)


def gear(m, at, radius, thick, teeth, color, bone):
    """A toothed wheel turning around x."""
    x, y, z = at
    points = []
    for i in range(teeth * 2):
        a, r = math.tau * i / (teeth * 2), radius * (1.0 if i % 2 else 0.84)
        points.append((z + r * math.cos(a), y + r * math.sin(a)))
    side_plate(m, x, thick, points, color, bone)


def base(m, paint, wide):
    """The cross on four jacks, the drum and the pedestal (its foot wide across)."""
    dark, light = shade(paint, -0.20), shade(paint, 0.08)
    n = 16
    ring = lambda y, r: oval(y, r, r, sides=n)
    m.loft([ring(0.12, wide + 0.06), ring(0.36, wide + 0.06), ring(0.41, wide + 0.02)], paint, "base")
    m.loft([ring(0.40, wide - 0.05), ring(0.44, wide - 0.05)], light, "base")
    m.loft([ring(0.43, wide - 0.12), ring(0.60, wide * 0.72), ring(0.78, wide * 0.60)], shade(paint, -0.05), "base")
    m.loft([ring(0.775, wide * 0.60 + 0.05), ring(0.825, wide * 0.60 + 0.05)], dark, "base")
    for i in range(8):  # ribs and bolts around the pedestal
        a = math.tau * (i + 0.5) / 8
        c, s = math.cos(a), math.sin(a)
        r0, r1 = wide - 0.07, wide * 0.60
        side = Vector((-s, 0, c)) * 0.014
        rib = [Vector((c * r, y, s * r)) for r, y in ((r1 - 0.06, 0.43), (r0, 0.43), (r0, 0.47), (r1 + 0.012, 0.76), (r1 - 0.06, 0.76))]
        m.loft([[p - side for p in rib], [p + side for p in rib]], light, "base")
        a += math.tau / 16
        stud(m, (math.cos(a) * (wide - 0.10), 0.435, math.sin(a) * (wide - 0.10)), (0, 1, 0), 0.026, dark, "base")
    for k in range(4):
        a = k * math.pi / 2
        out, across = Vector((math.sin(a), 0, -math.cos(a))), Vector((math.cos(a), 0, math.sin(a)))
        at = lambda along, y, aside=0.0: out * along + across * aside + Vector((0, y, 0))
        section = lambda along, low, high, w: [at(along, low, -w), at(along, low, w), at(along, high, w), at(along, high, -w)]
        # the root, the joint, the arm that folds up for the road
        m.loft([section(wide - 0.05, 0.13, 0.355, 0.19), section(0.99, 0.13, 0.345, 0.17)], paint, "base")
        m.tube([at(0.93, 0.235, -0.21), at(0.93, 0.235, 0.21)], 0.060, dark, "base", 7)
        m.loft([section(0.90, 0.145, 0.335, 0.115), section(1.55, 0.150, 0.315, 0.095), section(2.14, 0.155, 0.285, 0.085),
                section(2.20, 0.175, 0.265, 0.085)], light, "base")
        beam(m, [at(1.38, 0.235, 0.125), at(1.84, 0.235, 0.115)], 0.022, 0.028, dark, "base")
        for along in (1.40, 1.82):
            beam(m, [at(along, 0.235, 0.05), at(along, 0.235, 0.135)], 0.035, 0.035, dark, "base")
        # the jack: a foot, a screw and a crank
        foot = [[at(2.02 + dx * w, y, dz * w) for dx, dz in ((-1, -0.6), (-0.6, -1), (0.6, -1), (1, -0.6), (1, 0.6), (0.6, 1),
                                                            (-0.6, 1), (-1, 0.6))] for y, w in ((0.0, 0.20), (0.035, 0.20), (0.055, 0.10))]
        m.loft(foot, dark, "base")
        m.tube([at(2.02, 0.045), at(2.02, 0.40)], 0.052, paint, "base", 7)
        m.tube([at(2.02, 0.395), at(2.02, 0.44)], 0.072, light, "base", 7)
        beam(m, [at(2.02, 0.42), at(1.82, 0.42), at(1.80, 0.55)], 0.026, 0.026, dark, "base")
    # coupling boxes between the arms
    for x in (-1, 1):
        for z in (-1, 1):
            m.box((x * (wide * 0.72), 0.25, z * (wide * 0.72)), (0.16, 0.17, 0.20), dark, "base", (0, 45 * x * z, 0))


def mount(m, paint, plate_z):
    """The part that turns: a drum, two cheeks with the trunnions, balancing springs, seats and wheels."""
    dark, light = shade(paint, -0.20), shade(paint, 0.08)
    m.loft([oval(0.83, 0.37, 0.40, sides=16), oval(0.93, 0.37, 0.40, sides=16)], paint, "mount")
    m.box((0, 0.98, -0.18), (0.62, 0.12, 0.44), dark, "mount")
    m.box((0, 1.14, -0.26), (0.30, 0.24, 0.20), shade(paint, -0.35), "mount")
    cheek = [(-0.36, 0.90), (0.24, 0.90), (0.30, 1.12), (0.42, 1.34), (0.72, 1.56), (0.75, 1.72), (0.66, 1.80), (0.52, 1.79),
             (0.22, 1.68), (-0.12, 1.47), (-0.38, 1.20)]
    for x in (-1, 1):
        side_plate(m, x * 0.335, 0.055, cheek, paint, "mount")
        rim = [(-0.38, 1.20), (-0.12, 1.47), (0.22, 1.68), (0.52, 1.79), (0.66, 1.80)]
        beam(m, [(x * 0.345, y, z) for z, y in rim], 0.10, 0.030, light, "mount")
        beam(m, [(x * 0.345, y, z) for z, y in ((0.24, 0.92), (0.30, 1.12), (0.42, 1.34), (0.72, 1.56))], 0.10, 0.028, light,
             "mount")
        beam(m, [(x * 0.365, 1.66, 0.20), (x * 0.365, 1.36, 0.40)], 0.030, 0.026, light, "mount")
        beam(m, [(x * 0.365, 1.48, -0.08), (x * 0.365, 1.18, 0.26)], 0.030, 0.026, light, "mount")
        m.tube([(x * 0.30, TRUNNION.y, TRUNNION.z), (x * 0.42, TRUNNION.y, TRUNNION.z)], 0.105, light, "mount", 9)
        m.tube([(x * 0.40, TRUNNION.y, TRUNNION.z), (x * 0.45, TRUNNION.y, TRUNNION.z)], 0.055, dark, "mount", 7)
        for y, z in ((0.98, -0.28), (0.98, 0.16), (1.18, -0.30), (1.44, 0.44), (1.60, 0.16)):
            stud(m, (x * 0.362, y, z), (x, 0, 0), 0.024, dark, "mount")
        # boxes, gears and handwheels
        m.box((x * 0.41, 1.17, 0.02), (0.12, 0.24, 0.23), paint, "mount")
        m.box((x * 0.41, 1.36, 0.05), (0.10, 0.11, 0.22), light, "mount")
        for dy in (-0.07, 0.07):
            stud(m, (x * 0.47, 1.17 + dy, 0.09), (x, 0, 0), 0.018, dark, "mount")
        gear(m, (x * 0.42, 1.52, -0.22), 0.135, 0.045, 14, GEAR, "mount")
        m.tube([(x * 0.33, 1.52, -0.22), (x * 0.47, 1.52, -0.22)], 0.055, IRON, "mount", 7)
        handwheel(m, (x * 0.60, 1.07, -0.28), x, 0.175, IRON, "mount")
        handwheel(m, (x * 0.68, 0.92, 0.29), x, 0.205, IRON, "mount")
        beam(m, [(x * 0.34, 0.92, 0.29), (x * 0.52, 0.92, 0.29)], 0.08, 0.10, paint, "mount")
        # the balancing springs beside the tube
        m.tube([(x * 0.235, 1.235, 0.16), (x * 0.235, 1.235, -1.16)], 0.098, paint, "mount", 10)
        m.tube([(x * 0.235, 1.235, -1.15), (x * 0.235, 1.235, -1.18), (x * 0.235, 1.235, -1.38)], [0.105, 0.088, 0.088], IRON,
               "mount", 10)
        # the seat
        beam(m, [(x * 0.34, 0.88, 0.18), (x * 0.58, 0.68, 0.46), (x * 0.98, 0.69, 0.72), (x * 1.02, 0.69, 1.02)], 0.05, 0.05,
             paint, "mount")
        beam(m, [(x * 1.02, 0.69, 0.98), (x * 1.02, 0.76, 1.12), (x * 1.02, 1.08, 1.16)], 0.045, 0.030, paint, "mount")
        for low, high, w, tone in ((0.72, 0.75, 0.17, 0.0), (0.75, 0.805, 0.185, 0.10)):
            m.loft([oval(low, w, w, x * 1.02, 0.86, 8, 5.0), oval(high, w * 0.93, w * 0.93, x * 1.02, 0.86, 8, 5.0)],
                   shade(IRON, tone), "mount")
        m.box((x * 1.02, 1.09, 1.135), (0.32, 0.18, 0.05), shade(IRON, 0.08), "mount", (8, 0, 0), (0.85, 1))
        beam(m, [(x * 0.31, 1.02, -0.25), (x * 0.44, 1.05, -0.48), (x * 0.60, 1.05, plate_z)], 0.05, 0.06, dark, "mount")
        beam(m, [(x * 0.33, 1.30, -0.28), (x * 0.45, 1.42, plate_z + 0.16)], 0.04, 0.05, dark, "mount")
    # the gunner's sight on the left
    m.box((-0.50, 1.62, -0.06), (0.13, 0.13, 0.17), shade(GEAR, -0.15), "mount")
    m.tube([(-0.50, 1.66, -0.12), (-0.50, 1.66, -0.30)], 0.030, IRON, "mount", 6)
    beam(m, [(-0.36, 1.50, -0.02), (-0.50, 1.57, -0.04)], 0.05, 0.05, dark, "mount")


def barrel(m, paint):
    """Cradle, recoil cylinders, toothed arc and loading tray (barrel) and the tube with its breech (tube)."""
    dark, light = shade(paint, -0.20), shade(paint, 0.08)
    # above the tube
    m.tube([(0, 1.985, -0.86), (0, 1.985, 0.52)], 0.098, paint, "barrel", 10)
    m.tube([(0, 1.985, -0.95), (0, 1.985, -0.94), (0, 1.985, -0.85)], [0.050, 0.075, 0.103], IRON, "barrel", 10)
    m.tube([(0, 1.985, 0.50), (0, 1.985, 0.60)], 0.072, IRON, "barrel", 7)
    m.box((0, 2.085, 0.06), (0.11, 0.03, 0.40), light, "barrel")
    m.tube([(0, 2.09, 0.01), (0, 2.17, 0.01), (0, 2.20, 0.01)], [0.022, 0.022, 0.036], light, "barrel", 6)
    # below it
    beam(m, [(0, 1.46, -0.98), (0, 1.46, 0.42)], 0.23, 0.17, paint, "barrel")
    m.tube([(0, 1.46, -0.96), (0, 1.46, -1.02), (0, 1.46, -1.18)], [0.092, 0.080, 0.076], IRON, "barrel", 8)
    m.tube([(0, 1.46, -1.17), (0, 1.46, -1.21)], 0.040, IRON, "barrel", 6)
    m.box((0, 1.555, -0.80), (0.24, 0.10, 0.24), light, "barrel")
    # the sleeve that holds everything on the trunnions
    sleeve = [(-0.115, 1.40), (0.115, 1.40), (0.225, 1.56), (0.225, 1.84), (0.125, 2.10), (-0.125, 2.10), (-0.225, 1.84),
              (-0.225, 1.56)]
    m.loft([[(x, y, z) for x, y in sleeve] for z in (0.18, 0.46)], light, "barrel")
    m.loft([[(x * 1.06, 1.75 + (y - 1.75) * 1.05, z) for x, y in sleeve] for z in (0.30, 0.34)], paint, "barrel")
    for x in (-1, 1):
        m.box((x * 0.205, 1.63, 0.56), (0.07, 0.22, 0.42), paint, "barrel")
        m.tube([(x * 0.20, TRUNNION.y, TRUNNION.z), (x * 0.31, TRUNNION.y, TRUNNION.z)], 0.075, dark, "barrel", 8)
        beam(m, [(x * 0.135, 1.46, -0.70), (x * 0.150, 1.74, -0.70), (x * 0.085, 2.09, -0.70)], 0.030, 0.045, light, "barrel")
    m.box((0, 2.095, -0.70), (0.19, 0.022, 0.045), light, "barrel")
    # the loading tray behind the breech
    floor = [(0.40, 1.42), (1.52, 1.42), (1.62, 1.535), (0.40, 1.535)]
    side_plate(m, 0, 0.23, [(0.40, 1.40), (1.48, 1.40), (1.55, 1.485), (0.40, 1.485)], paint, "barrel")
    for x in (-1, 1):
        side_plate(m, x * 0.125, 0.024, floor, light, "barrel")
        for z in (1.18, 1.42):
            stud(m, (x * 0.137, 1.455, z), (x, 0, 0), 0.026, dark, "barrel")
    # the toothed arc that lifts the barrel
    arc, n = [], 20
    for i in range(n + 1):
        a = math.radians(-128 + 82 * i / n)
        for k, r in ((0, 0.53), (0.45, 0.565)):
            if i + k <= n:
                b = a + math.radians(82 / n) * k
                arc.append((TRUNNION.z + r * math.cos(b), TRUNNION.y + r * math.sin(b)))
    for i in range(5, -1, -1):
        a = math.radians(-128 + 82 * i / 5)
        arc.append((TRUNNION.z + 0.44 * math.cos(a), TRUNNION.y + 0.44 * math.sin(a)))
    # as a strip of quads, for a clean bend
    outer, inner = arc[:-6], list(reversed(arc[-6:]))
    last = len(outer) - 1
    for i in range(5):
        part = outer[i * last // 5:(i + 1) * last // 5 + 1]
        side_plate(m, 0, 0.055, part + [inner[i + 1], inner[i]], GEAR, "barrel")
    for a in (-122, -87, -52):
        d = Vector((0, math.sin(math.radians(a)), math.cos(math.radians(a))))
        beam(m, [TRUNNION + d * 0.20, TRUNNION + d * 0.46], 0.04, 0.05, shade(GEAR, -0.1), "barrel")
    # the tube
    m.tube([(0, AXIS, z) for z in (0.62, -1.50, -1.52)], [0.115, 0.108, 0.095], IRON, "tube", 12)
    m.tube([(0, AXIS, z) for z in (-1.50, -1.60, -1.61, -2.04, -2.13)], [0.095, 0.095, 0.112, 0.104, 0.080], paint, "tube", 12)
    m.tube([(0, AXIS, z) for z in (-2.10, -3.48, -3.52, -3.645)], [0.078, 0.062, 0.072, 0.072], IRON, "tube", 12)
    m.tube([(0, AXIS, -3.640), (0, AXIS, -3.652)], 0.044, shade(DARK, -0.5), "tube", 8)
    # the breech, open on the left, with its sliding block
    m.box((0, 1.705, 0.86), (0.36, 0.33, 0.42), IRON, "tube", (0, 180, 0), bevel=0.040)
    m.box((0, 1.705, 0.60), (0.27, 0.27, 0.14), shade(IRON, 0.08), "tube")
    m.box((0, 1.720, 0.95), (0.375, 0.15, 0.17), shade(IRON, -0.45), "tube")
    m.box((0, 1.885, 0.86), (0.15, 0.05, 0.20), shade(IRON, 0.10), "tube", taper=(0.8, 0.8))
    m.tube([(0, AXIS, 1.068), (0, AXIS, 1.078)], 0.095, shade(IRON, -0.6), "tube", 10)
    m.tube([(0, 1.925, 0.86), (0, 1.985, 0.79), (0, 1.985, 0.58)], 0.026, STEEL, "tube", 6)
    m.tube([(0.17, 1.66, 0.95), (0.27, 1.64, 0.97), (0.29, 1.56, 1.02)], 0.020, STEEL, "tube", 5)


def our_shield(m, paint):
    """Two bent wings with rounded shoulders; the lower half stands steeper than the upper one."""
    lean = lambda y: -0.86 + (y - 0.82) * 0.10 if y < 1.46 else -0.796 + (y - 1.46) * 0.62
    shield(m, paint, lean, 0.82, 1.46, [(0.52, 0.0, 1.0, 1.99), (0.72, 0.02, 0.99, 1.99), (0.90, 0.14, 0.96, 1.95),
                                        (0.985, 0.36, 0.93, 1.84)], (0, 0.62, -1), 0.66)


def enemy_shield(m, paint):
    """Straight plates: narrower towards the top, with the side walls folded back at an angle."""
    lean = lambda y: -0.93 + (y - 0.57) * 0.29
    shield(m, paint, lean, 0.57, 1.40, [(0.52, 0.0, 1.0, 2.085), (0.72, 0.0, 1.0, 2.085), (0.88, 0.0, 1.0, 2.085),
                                        (1.11, 0.34, 0.895, 2.07)], (0, 0.29, -1), 0.80)


def shield(m, paint, lean, low, waist, columns, out, side):
    """Both halves with a gap for the barrel, and a visor hole on the gunner's side.
    lean: z of the plate at a height; columns: (x at the foot, how far back, x scale at the top, height of the top);
    side: x of the outer bolts, where the plate is still flat."""
    thick, light, dark, out = 0.025, shade(paint, 0.07), shade(paint, -0.25), Vector(out)
    top = columns[0][3]
    levels = [(low, 0.0), (1.01, 0.0), (1.05, 0.375), (waist - 0.10, 0.375), (waist, 0.255), (1.59, 0.255), (1.84, 0.255),
              (top, 0.255)]
    n = len(columns) + 1
    for x in (-1, 1):
        rows = []
        for y, gap in levels:
            up = (y - low) / (top - low)
            row = [Vector((x * gap, y, lean(y)))]
            for px, back, narrow, high in columns:
                py = high if y == top else y
                row.append(Vector((x * px * (1 - (1 - narrow) * up), py, lean(py) + back * (1 - 0.25 * up))))
            rows.append(row)
        size = len(rows) * n
        verts = [p + Vector((0, 0, d)) for d in (0, thick) for row in rows for p in row]
        solid = {(r, i) for r in range(len(rows) - 1) for i in range(n - 1)}
        if x < 0:
            solid.remove((5, 1))
        faces, colors = [], []
        for r, i in sorted(solid):
            a, b, c, d = r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i
            faces += [(a, d, c, b), (size + a, size + b, size + c, size + d)]
            colors += [paint, shade(paint, -0.12)]
            for p, q, r2, i2 in ((a, b, r - 1, i), (b, c, r, i + 1), (c, d, r + 1, i), (d, a, r, i - 1)):
                if (r2, i2) not in solid:  # a rim around the plate and the hole
                    faces.append((p, q, size + q, size + p))
                    colors.append(shade(paint, 0.22))
        m.add(verts, faces, colors, "mount", 0.03)
        at = lambda px, py: Vector((x * px, py, lean(py)))
        if x > 0:
            flap = [at(0.58, 1.68), at(0.72, 1.68), at(0.72, 1.82), at(0.58, 1.82)]
            plate(m, [p + out * 0.025 for p in flap], 0.03, out, light, "mount")
            slit = [at(0.37, 1.56), at(0.42, 1.56), at(0.42, 1.80), at(0.37, 1.80)]
            plate(m, [p + out * 0.018 for p in slit], 0.03, out, dark, "mount")
        else:
            flap = [at(0.50, 1.90), at(0.72, 1.90), at(0.72, 1.855), at(0.50, 1.855)]
            plate(m, [p + out * 0.030 for p in flap], 0.035, out, light, "mount")
        for px, py in ((0.33, 1.92), (0.43, 1.92), (0.33, 1.52), (side, 1.52), (0.42, low + 0.09), (0.42, low + 0.17),
                       (side, low + 0.09), (side, 1.93)):
            stud(m, at(px, py) + out * 0.004, out, 0.026, dark, "mount")


# --- the models -------------------------------------------------------------------------------------------


def heavy_gun():
    m = Model(BONES, 4)
    base(m, OLIVE, 0.54)
    mount(m, OLIVE, -0.72)
    our_shield(m, OLIVE)
    barrel(m, OLIVE)
    return m


def enemy_heavy_gun():
    m = Model(BONES, 9)
    base(m, GREY, 0.46)
    mount(m, GREY, -0.74)
    enemy_shield(m, GREY)
    barrel(m, GREY)
    return m


def heavy_shell(whole):
    """Along -z, 0.98 m long; the spent case is the same thing without the projectile."""
    m = Model({})
    m.tube([(0, 0, 0.490), (0, 0, 0.465)], 0.066, BRASS, "", 10)
    m.tube([(0, 0, 0.467), (0, 0, 0.452)], 0.054, shade(BRASS, -0.3), "", 10)
    m.tube([(0, 0, 0.455), (0, 0, -0.030), (0, 0, -0.085), (0, 0, -0.165)], [0.061, 0.058, 0.048, 0.047], BRASS, "", 10)
    if whole:
        m.tube([(0, 0, -0.163), (0, 0, -0.192)], 0.050, COPPER, "", 10)
        m.tube([(0, 0, z) for z in (-0.190, -0.300, -0.365, -0.425, -0.490)], [0.046, 0.046, 0.039, 0.025, 0.004],
               [STEEL, STEEL, COPPER, GUNMETAL], "", 10)
    else:
        m.tube([(0, 0, -0.164), (0, 0, -0.169)], 0.040, shade(BRASS, -0.75), "", 10)
    return m


def main():
    for name, model in (("heavy_gun", heavy_gun()), ("enemy_heavy_gun", enemy_heavy_gun()),
                        ("heavy_shell", heavy_shell(True)), ("heavy_shell_case", heavy_shell(False))):
        write_glb(os.path.join(OUT, name + ".glb"), name, bake(model), model.bones or None)


if __name__ == "__main__":
    main()
