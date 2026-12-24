"""Builds the trucks of both sides and their canvas covers, after docs/references/{truck,enemy_truck}.jpg.

    blender -b --python-exit-code 1 -P tools/blender/trucks.py

The origin is on the ground under the middle of the truck; the front is at -z. A cover has its truck's origin, so it
drops onto the bed when both get the same transform. The wheels are bones at their axles: wheel_l_0 and wheel_r_0
are the front ones. The bed is hollow with a flat floor for crates:

    truck:        floor at y 1.22, inside x -1.05..1.05, z 0.03..2.83
    enemy_truck:  floor at y 1.18, inside x -1.07..1.07, z -0.19..2.71
"""
import math
import os
import sys
from collections import Counter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, low_poly_faces, rgb, shade, write_glb  # noqa: E402
from soldier import GUNMETAL, OUT, STEEL, WOOD  # noqa: E402

OLIVE = rgb("656c47")
OLIVE_CANVAS = rgb("8d8a62")
OLIVE_WOOD = rgb("825a3a")
GREY = rgb("5d6b77")
GREY_CANVAS = rgb("68777d")
GREY_WOOD = rgb("5b4d42")
TYRE = rgb("3f3e3b")
DARK = rgb("2b2d2c")
GLASS = rgb("9fb2b8")
LAMP = rgb("dedac6")
TAIL_LAMP = rgb("a8372c")


# --- shapes shared with heavy_guns.py ---------------------------------------------------------------------


def beam(m, points, wide, high, color, bone, **kw):
    """A bar with a rectangular section along points."""
    m.tube(points, (wide / math.sqrt(2), high / math.sqrt(2)), color, bone, 4, **kw)


def plate(m, points, thick, out, color, bone, **kw):
    """A flat (or slightly bent) polygon with its front face in points; out tells which way it looks."""
    points = [Vector(p) for p in points]
    back = Vector(out).normalized() * thick
    m.loft([[p - back for p in points], points], color, bone, **kw)


def window(m, points, out, lip, frame, glass, bone):
    """A pane sunk into a raised frame, on top of a surface through points."""
    points, out = [Vector(p) for p in points], Vector(out).normalized()
    n = len(points)
    inner = [p + ((points[(i + 1) % n] - p).normalized() + (points[i - 1] - p).normalized()) * lip
             for i, p in enumerate(points)]
    rings = [[p - out * 0.02 for p in points], [p + out * 0.020 for p in points],
             [p + out * 0.020 for p in inner], [p + out * 0.005 for p in inner]]
    verts = [p for ring in rings for p in ring]
    faces = [(r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i)
             for r in range(3) for i in range(n)]
    faces += [tuple(reversed(range(n))), tuple(3 * n + i for i in range(n))]
    m.add(verts, faces, [frame] * (len(faces) - 1) + [glass], bone, 0.03)


def panel(m, points, out, color, bone):
    """A door or a hatch lying on a surface, with a dark seam around it."""
    points, out = [Vector(p) for p in points], Vector(out).normalized()
    n = len(points)
    wider = [p - ((points[(i + 1) % n] - p).normalized() + (points[i - 1] - p).normalized()) * 0.012
             for i, p in enumerate(points)]
    plate(m, [p + out * 0.004 for p in wider], 0.02, out, shade(color, -0.55), bone)
    plate(m, [p + out * 0.010 for p in points], 0.02, out, color, bone)


def stud(m, at, out, size, color, bone):
    """A bolt head: a little pyramid."""
    out = Vector(out).normalized()
    a = out.orthogonal().normalized()
    b = out.cross(a)
    at = Vector(at)
    base = [at + (a * math.cos(k * math.pi / 2) + b * math.sin(k * math.pi / 2)) * size for k in range(4)]
    m.add(base + [at + out * size * 0.8], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], color, bone)


def lathe(m, at, side, rings, n, color, bone, twist=()):
    """A solid turned around x through at: rings are (outwards, radius), color a function of (band, segment)."""
    verts, faces, colors = [], [], []
    for r, (dx, radius) in enumerate(rings):
        for i in range(n):
            a = math.tau * (i + (0.5 if r in twist else 0.0)) / n
            verts.append((at[0] + side * dx, at[1] + radius * math.sin(a), at[2] + radius * math.cos(a)))
    for r in range(len(rings) - 1):
        for i in range(n):
            faces.append((r * n + i, r * n + (i + 1) % n, (r + 1) * n + (i + 1) % n, (r + 1) * n + i))
            colors.append(color(r, i))
    faces += [tuple(reversed(range(n))), tuple((len(rings) - 1) * n + i for i in range(n))]
    m.add(verts, faces, colors + [color(0, 0), color(len(rings) - 2, 1)], bone)


# --- parts of a truck -------------------------------------------------------------------------------------


def wheel(m, at, side, paint, bone, radius=0.48, width=0.27):
    """A tyre with chevron lugs and a dished steel rim, outside towards side."""
    h, r = width / 2, radius
    lugs = lambda i: shade(TYRE, (0.13, -0.16, 0.0)[i % 3])
    look = lambda band, i: (lugs(i + band) if band < 2 else shade(TYRE, (0.06, 0.0, 0.03)[i % 3]) if band == 2 else
                            shade(paint, 0.10) if band == 3 else DARK if i % 3 == 0 else paint)
    lathe(m, at, side, [(-h, r - 0.03), (0, r), (h, r - 0.03), (h - 0.005, r - 0.185), (h - 0.045, r - 0.205),
                        (h - 0.075, r - 0.345)], 15, look, bone, (1,))
    m.tube([(at[0] + side * (h - 0.08), at[1], at[2]), (at[0] + side * (h - 0.02), at[1], at[2]),
            (at[0] + side * (h + 0.015), at[1], at[2])], [0.115, 0.080, 0.045], shade(paint, 0.08), bone, 6)


def inner_tyre(m, at, bone, radius=0.48, width=0.25):
    lugs = lambda band, i: shade(TYRE, 0.13 if (i + band) % 2 else -0.16)
    lathe(m, at, 1, [(-width / 2, radius - 0.03), (0, radius), (width / 2, radius - 0.03)], 12, lugs, bone, (1,))


def cab_ring(y, w, front, back, r, bow=0.0):
    """A rounded rectangle seen from above, with a windscreen that bows forward by bow in the middle."""
    half = [(w - r, front), (w - 0.3 * r, front + 0.3 * r), (w, front + r), (w, back - r), (w - 0.3 * r, back - 0.3 * r),
            (w - r, back)]
    return ([(0, y, front - bow)] + [(x, y, z) for x, z in half] + [(-x, y, z) for x, z in reversed(half)])


def hood(m, stations, half, color, bow=2):
    """Lofted from the nose (first) to the windscreen. stations: (z, half width, bottom, top, bulge, lean);
    half: the section from the bottom edge up to the middle, as fractions."""
    rings = []
    for z, w, low, high, bulge, lean in stations:
        at = lambda fx, fy: (fx * w, low + fy * (high - low), z - bulge * (1 - abs(fx) ** bow) + lean * fy)
        rings.append([at(*p) for p in half] + [at(-x, y) for x, y in reversed(half) if x > 0])
    m.loft(rings, color, "body")


def fender(m, side, path, inner, outer, lip, color):
    """A mudguard: a sheet bent along path [(z, y, how far the outer edge lies behind)], with a rolled rim.
    inner: x of the edge at the body, a function of z."""
    rings = []
    for i, (z, y, skew) in enumerate(path):
        a, b = path[max(i - 1, 0)], path[min(i + 1, len(path) - 1)]
        along = Vector((0, b[1] - a[1], b[0] - a[0])).normalized()
        up = Vector((0, along.z, -along.y))
        at = lambda x, down, k=1.0: Vector((side * x, y, z + skew * k)) - up * down
        rings.append([at(inner(z), 0, 0.0), at(outer - 0.10, 0), at(outer, 0.045), at(outer, lip), at(outer - 0.035, lip),
                      at(outer - 0.05, 0.075), at(inner(z), 0.04, 0.0)])
    m.loft(rings, color, "body")


def jerrycan(m, at, side, color):
    """Standing, its large face towards side."""
    x, y, z = at
    m.box((x, y + 0.20, z), (0.13, 0.40, 0.30), color, "body", bevel=0.0, taper=(0.9, 0.92))
    for turn in (38, -38):
        m.box((x + side * 0.062, y + 0.19, z), (0.020, 0.030, 0.36), shade(color, 0.12), "body", (turn, 0, 0))
    m.box((x, y + 0.42, z + 0.02), (0.05, 0.05, 0.16), shade(color, -0.12), "body", taper=(0.8, 0.6))
    m.box((x, y + 0.42, z - 0.125), (0.05, 0.05, 0.05), shade(color, -0.2), "body", (25, 0, 0))


def headlight(m, at, r, color):
    x, y, z = at
    m.tube([(x, y, z + 0.20), (x, y, z + 0.11), (x, y, z - 0.015)], [r * 0.35, r * 0.88, r * 1.08], color, "body", 9)
    m.tube([(x, y, z - 0.010), (x, y, z - 0.030)], [r * 0.88, r * 0.55], LAMP, "body", 9, jitter=0.02)


def mirror(m, side, foot, at, color):
    m.tube([foot, at], 0.012, shade(color, -0.2), "body", 3)
    x, y, z = at
    m.tube([(x, y, z - 0.022), (x, y, z + 0.008)], [0.050, 0.086], color, "body", 7)
    m.tube([(x, y, z + 0.006), (x, y, z + 0.014)], 0.068, GLASS, "body", 7)


def hook(m, x, y, z, color, front=-1):
    m.tube([(x, y - 0.05, z - 0.10 * front), (x, y - 0.03, z), (x, y + 0.06, z + 0.03 * front),
            (x, y + 0.08, z - 0.04 * front)], 0.018, color, "body", 4)


def boards(m, a, b, out, thick, levels, color, tone):
    """Planks from a to b (x, z), stacked at levels [(bottom, top)]; out: the side they face."""
    for i, (low, high) in enumerate(levels):
        middle = Vector(((a[0] + b[0]) / 2, (low + high) / 2, (a[1] + b[1]) / 2))
        size = (thick, high - low, abs(b[1] - a[1])) if out[0] else (abs(b[0] - a[0]), high - low, thick)
        m.box(middle, size, shade(color, tone[i % len(tone)]), "body")


def bed(m, floor, front, back, w, levels, posts, wood, metal, post_color, strap):
    """The cargo bed: an open box of planks. posts: z of the side posts."""
    tone = (-0.10, 0.04, -0.04, 0.09, 0.0, -0.07, 0.06)
    count = 11
    step = 2 * w / count
    m.box((0, floor - 0.045, (front + back) / 2), (2 * w - 0.02, 0.03, back - front - 0.02), shade(wood, -0.6), "body")
    for i in range(count):
        m.box((-w + step * (i + 0.5), floor - 0.018, (front + back) / 2), (step - 0.012, 0.036, back - front - 0.05),
              shade(wood, tone[(i * 3) % 7]), "body")
    # the frame under the planks and the sills across
    for x in (-1, 1):
        m.box((x * (w + 0.005), floor - 0.07, (front + back) / 2), (0.09, 0.10, back - front + 0.08), post_color, "body")
    for z in (front, back):
        m.box((0, floor - 0.07, z), (2 * w - 0.08, 0.10, 0.08), post_color, "body")
    for i in range(4):
        m.box((0, floor - 0.135, front + (back - front) * (0.10 + 0.27 * i)), (2 * w - 0.10, 0.09, 0.09),
              shade(post_color, -0.2), "body")
    top = levels[-1][1]
    for x in (-1, 1):
        boards(m, (x * w, front + 0.02), (x * w, back - 0.02), (x, 0), 0.045, levels, wood, tone[1 + x:] + tone[:1 + x])
        for z in posts:
            m.box((x * (w + 0.040), (floor - 0.11 + top) / 2 + 0.01, z), (0.045, top - floor + 0.14, strap),
                  shade(post_color, 0.05), "body")
            for y in (levels[2][1] - 0.06, top - 0.04):
                stud(m, (x * (w + 0.062), y, z), (x, 0, 0), 0.020, metal, "body")
    for z, side in ((front, -1), (back, 1)):
        boards(m, (-w + 0.01, z), (w - 0.01, z), (0, side), 0.045, levels, wood, tone[2:] + tone[:2])
        for x in (-0.68 * w, 0, 0.68 * w):
            high = top if x else levels[2][1]
            m.box((x, (floor - 0.10 + high) / 2, z + side * 0.034), (strap, high - floor + 0.10, 0.030),
                  metal if side > 0 else post_color, "body")
        for x in (-w, w):  # corner posts
            m.box((x, (floor - 0.10 + top) / 2 + 0.01, z), (0.075, top - floor + 0.13, 0.075), shade(post_color, -0.04),
                  "body")
    for x in (-1, 1):  # the tailgate's latches
        beam(m, [(x * (w - 0.16), levels[2][1] - 0.05, back + 0.045), (x * (w + 0.06), levels[2][1] - 0.05, back + 0.045)],
             0.030, 0.045, metal, "body")
        beam(m, [(x * (w + 0.055), levels[2][1] + 0.01, back + 0.04), (x * (w + 0.055), levels[2][1] - 0.13, back + 0.05)],
             0.025, 0.025, metal, "body")


def cover(front, back, half, hoops, color, posts, foot, seed):
    """Canvas over hoops, sagging between them; open at both ends. half: the section from the foot up, (x, y)."""
    m = Model({}, seed)
    section = half + [(-x, y) for x, y in reversed(half) if x > 0]
    count, middle = len(section), (len(section) - 1) / 2
    inside = [(x - (0.03 if x > 0 else -0.03 if x < 0 else 0) * min(1, abs(x) * 2), y - (0.035 if 0 < i < count - 1 else 0))
              for i, (x, y) in enumerate(section)]
    rows = 2 * hoops - 1
    outer, inner = [], []
    for r in range(rows):
        z = front + (back - front) * r / (rows - 1)
        sag = r % 2
        ring = []
        for i, (x, y) in enumerate(section):
            wall = abs(i - middle) / middle  # 0 in the middle of the roof, 1 at the feet
            roof = 1 - wall
            fold = m.rng.uniform(-1, 1)
            ends = 0.0 if r in (0, rows - 1) else 1.0
            pull = 0.0 if i in (0, count - 1) else (0.022 * sag + 0.012 * fold * ends)
            if (i % 2 == 1) != (sag == 1) and wall > 0.4:
                pull -= 0.012 * ends
            ring.append(Vector((x - pull * (1 if x > 0 else -1 if x < 0 else 0),
                                y - (0.055 * sag * min(1, roof * 1.6) + 0.010 * fold * ends if 0 < i < count - 1
                                     else -0.05 * sag),
                                z + 0.05 * fold * ends * sag)))
        outer.append(ring)
        inner.append([Vector((x, y, z)) + (o - Vector((sx, sy, o.z))) for (x, y), o, (sx, sy) in
                      zip(inside, ring, section)])
    verts = [p for ring in outer for p in ring] + [p for ring in inner for p in ring]
    base = rows * count
    faces, colors = [], []
    for r in range(rows - 1):
        for i in range(count - 1):
            a, b, c, d = r * count + i, r * count + i + 1, (r + 1) * count + i + 1, (r + 1) * count + i
            tone = m.rng.uniform(-0.05, 0.05)
            if (r + i) % 2:
                faces += [(a, b, c), (a, c, d)]
            else:
                faces += [(a, b, d), (b, c, d)]
            colors += [shade(color, tone), shade(color, tone * 0.3)]
            faces.append((base + d, base + c, base + b, base + a))
            colors.append(shade(color, -0.42))
        for i in (0, count - 1):  # the hems
            a, d = r * count + i, (r + 1) * count + i
            faces.append((a, d, base + d, base + a) if i == 0 else (d, a, base + a, base + d))
            colors.append(shade(color, -0.15))
    for r in (0, rows - 1):
        for i in range(count - 1):
            a, b = r * count + i, r * count + i + 1
            faces.append((b, a, base + a, base + b) if r == 0 else (a, b, base + b, base + a))
            colors.append(shade(color, -0.12))
    m.add(verts, faces, colors, "", 0.03)
    x, y = half[0]
    for k in range(hoops):
        z = front + (back - front) * k / (hoops - 1)
        z += 0.05 if k == 0 else -0.05 if k == hoops - 1 else 0
        for side in (-1, 1):
            m.box((side * (x - 0.045), (foot + y + 0.75) / 2, z), (0.026, y + 0.75 - foot, 0.040), posts, "")
    return m


def running_gear(m, paint, rail, front, back, axles, r):
    """Frame rails, cross members, axles, springs and the shaft."""
    dark = shade(paint, -0.45)
    for x in (-1, 1):
        beam(m, [(x * 0.36, rail, front), (x * 0.36, rail, back)], 0.09, 0.17, dark, "body")
        for z in axles:
            m.tube([(x * 0.44, r + 0.20, z - 0.42), (x * 0.44, r + 0.06, z), (x * 0.44, r + 0.20, z + 0.42)], (0.035, 0.030),
                   shade(DARK, 0.06), "body", 4)
    for z in axles:
        m.tube([(-0.80, r, z), (0, r, z), (0.80, r, z)], [0.045, 0.14, 0.045], dark,
               "body", 6)
    m.tube([(0, r + 0.10, axles[0] + 0.6), (0, r, axles[-1])], 0.035, shade(DARK, 0.1), "body", 5)


def wheel_bones(places):
    """places: [(half track, radius, z)] from the front."""
    bones = {"body": (None, (0, 0, 0))}
    for i, (x, y, z) in enumerate(places):
        bones["wheel_l_%d" % i] = ("body", (-x, y, z))
        bones["wheel_r_%d" % i] = ("body", (x, y, z))
    return bones


# --- the trucks -------------------------------------------------------------------------------------------


def truck():
    r = 0.48
    m = Model(wheel_bones([(0.86, r, -2.08), (0.84, r, 0.92), (0.84, r, 1.98)]), 5)
    paint, dark, light = OLIVE, shade(OLIVE, -0.18), shade(OLIVE, 0.08)
    running_gear(m, paint, 0.98, -2.72, 2.78, (-2.08, 0.92, 1.98), r)
    m.box((0, 0.88, -2.05), (0.66, 0.24, 1.15), shade(DARK, 0.05), "body")
    # the cab: round shoulders and a domed roof
    rings = [(0.84, 0.70, -1.46, -0.46, 0.12, 0.0), (1.50, 0.735, -1.46, -0.435, 0.14, 0.0),
             (1.79, 0.735, -1.46, -0.435, 0.16, 0.05), (2.16, 0.695, -1.295, -0.440, 0.18, 0.05),
             (2.27, 0.640, -1.220, -0.480, 0.20, 0.05), (2.345, 0.500, -1.080, -0.580, 0.20, 0.04),
             (2.375, 0.270, -0.950, -0.700, 0.12, 0.02)]
    m.loft([cab_ring(*ring) for ring in rings],
           [paint, shade(paint, 0.03), paint, paint, light, shade(paint, 0.12)], "body", jitter=0.035)
    for x in (-1, 1):
        # split windscreen, side windows, doors
        window(m, [(x * 0.018, 1.815, -1.499), (x * 0.565, 1.815, -1.449), (x * 0.510, 2.145, -1.302),
                   (x * 0.018, 2.145, -1.352)], (0, 0.40, -0.92), 0.022, shade(DARK, 0.12), GLASS, "body")
        side = lambda y, z: (x * (0.735 - 0.040 * max(0, y - 1.79) / 0.37), y, z)
        window(m, [side(1.80, -1.26), side(1.80, -0.62), side(2.08, -0.62), side(2.135, -0.68), side(2.135, -1.02),
                   side(2.04, -1.13)], (x, 0.10, 0), 0.030, dark, GLASS, "body")
        panel(m, [side(0.90, -1.12), side(0.90, -0.58), side(1.74, -0.58), side(1.74, -1.27), side(1.15, -1.27)],
              (x, 0, 0), shade(paint, 0.04), "body")
        beam(m, [(x * 0.752, 1.62, -0.80), (x * 0.752, 1.62, -0.64)], 0.030, 0.030, light, "body")
        m.tube([(x * 0.20, 2.225, -1.300), (x * 0.33, 1.93, -1.435)], 0.009, DARK, "body", 3)
        mirror(m, x, (x * 0.70, 1.70, -1.30), (x * 0.93, 1.90, -1.40), paint)
    window(m, [(0.25, 1.86, -0.436), (-0.25, 1.86, -0.436), (-0.25, 2.10, -0.440), (0.25, 2.10, -0.440)], (0, 0, 1), 0.03,
           dark, GLASS, "body")
    # the round hood with its rounded nose
    half = [(1.0, 0.0), (1.0, 0.62), (0.94, 0.80), (0.74, 0.93), (0.40, 0.985), (0.0, 1.0)]
    hood(m, [(-2.66, 0.325, 0.88, 1.56, 0.09, 0.03), (-2.60, 0.365, 0.87, 1.645, 0.09, 0.03),
             (-2.42, 0.390, 0.86, 1.700, 0.04, 0.0), (-1.62, 0.545, 0.86, 1.785, 0.0, 0.0),
             (-1.38, 0.660, 0.86, 1.800, 0.0, 0.0)], half, paint)
    nose = lambda x: -2.665 - 0.09 * (1 - (x / 0.325) ** 2)
    bar = lambda xs, low, high, fore, deep, color: m.loft(
        [[(x, low, nose(x) - fore), (x, high, nose(x) - fore), (x, high, nose(x) - fore + deep),
          (x, low, nose(x) - fore + deep)] for x in xs], color, "body")
    bar((-0.285, -0.15, 0, 0.15, 0.285), 0.90, 1.52, 0.004, 0.05, DARK)
    for i in range(8):
        y = 0.915 + i * 0.077
        bar((-0.29, -0.11, 0.11, 0.29), y, y + 0.034, 0.026, 0.035, light if i % 2 else paint)
    for x in (-0.29, 0, 0.29):
        beam(m, [(x * 1.06, 0.87, nose(x) - 0.004), (x * 1.06, 1.55, nose(x) - 0.004)], 0.035, 0.075, paint, "body")
    bar((-0.31, -0.13, 0.13, 0.31), 1.515, 1.565, 0.045, 0.08, light)
    beam(m, [(0, 1.655, -2.60), (0, 1.722, -2.42), (0, 1.800, -1.66)], 0.022, 0.030, light, "body")
    beam(m, [(-0.45, 1.60, -1.655), (-0.40, 1.735, -1.655), (0, 1.800, -1.655), (0.40, 1.735, -1.655), (0.45, 1.60, -1.655)],
         0.018, 0.020, dark, "body")
    for x in (-1, 1):
        for i in range(6):
            z = -2.12 + i * 0.075
            w = 0.390 + (z + 2.42) * 0.194
            m.box((x * (w + 0.006), 1.36, z), (0.030, 0.19, 0.034), light, "body", (0, -11 * x, 0))
        fender(m, x, [(-2.60, 1.08, 0.03), (-2.52, 1.165, 0.0), (-2.30, 1.225, 0.0), (-2.02, 1.235, 0.0), (-1.80, 1.185, 0.0),
                      (-1.60, 1.03, 0.0), (-1.46, 0.80, 0.0), (-1.40, 0.63, 0.0)], lambda z: 0.38 + max(0, z + 2.45) * 0.20, 1.03, 0.12, paint)
        headlight(m, (x * 0.60, 1.365, -2.50), 0.115, paint)
        m.box((x * 0.60, 1.22, -2.42), (0.06, 0.10, 0.08), dark, "body")
        m.tube([(x * 0.86, 1.265, -2.40), (x * 0.86, 1.265, -2.49), (x * 0.86, 1.265, -2.50)], [0.030, 0.045, 0.040],
               [paint, LAMP], "body", 6)
        # running board, skirt, jerrycan
        m.box((x * 0.80, 0.625, -0.93), (0.42, 0.05, 1.00), dark, "body")
        m.box((x * 0.68, 0.74, -0.90), (0.08, 0.22, 0.90), shade(paint, -0.06), "body")
        jerrycan(m, (x * 0.89, 0.65, -1.12), x, light)
        hook(m, x * 0.40, 0.98, -2.83, dark)
        # tail: mudflaps, lamps, bumperettes
        m.box((x * 0.84, 0.83, 2.60), (0.46, 0.46, 0.022), shade(paint, -0.06), "body", (4, 0, 0))
        m.tube([(x * 0.80, 0.97, 2.61), (x * 0.80, 0.97, 2.645)], 0.052, TAIL_LAMP, "body", 7)
        m.box((x * 0.34, 0.86, 2.84), (0.24, 0.19, 0.10), paint, "body")
    beam(m, [(-0.88, 0.78, -2.74), (-0.58, 0.78, -2.85), (0.58, 0.78, -2.85), (0.88, 0.78, -2.74)], 0.07, 0.20, light, "body")
    for x in (-0.36, 0.36):
        m.box((x, 0.80, -2.75), (0.09, 0.14, 0.16), dark, "body")
    m.box((0, 0.90, 2.78), (0.90, 0.10, 0.06), dark, "body")
    # behind the cab: the spare wheel in its rack, the fuel tank and a tool box
    m.box((0, 1.03, -0.24), (1.30, 0.07, 0.10), dark, "body")
    m.box((-0.47, 1.28, -0.095), (0.07, 0.55, 0.035), dark, "body")
    beam(m, [(-0.99, 1.06, -0.24), (-0.99, 1.54, -0.24), (-0.80, 1.54, -0.05), (-0.14, 1.54, -0.05)], 0.030, 0.045, paint,
         "body")
    spare(m, (-0.47, 1.50, -0.245), paint)
    m.box((0.50, 1.22, -0.25), (0.62, 0.34, 0.26), paint, "body", taper=(0.96, 0.9))
    m.box((0.50, 1.40, -0.25), (0.64, 0.035, 0.27), light, "body")
    m.tube([(-0.84, 0.76, -0.38), (-0.84, 0.76, 0.34)], 0.200, paint, "body", 8)
    for z in (-0.24, 0.20):
        m.tube([(-0.84, 0.76, z - 0.02), (-0.84, 0.76, z + 0.02)], 0.212, dark, "body", 8)
    m.tube([(-0.92, 0.92, -0.08), (-0.95, 1.00, -0.08)], [0.050, 0.055], light, "body", 6)
    m.box((0.82, 0.78, 0.00), (0.36, 0.34, 0.66), dark, "body")
    m.box((0.84, 0.965, 0.00), (0.38, 0.04, 0.68), paint, "body")
    levels = [(1.23, 1.360), (1.368, 1.500), (1.508, 1.640), (1.700, 1.795), (1.835, 1.930), (1.970, 2.065)]
    bed(m, 1.22, 0.0, 2.86, 1.075, levels, (0.70, 1.43, 2.16), OLIVE_WOOD, shade(paint, -0.05), OLIVE_WOOD, 0.085)
    for i, z in enumerate((-2.08, 0.92, 1.98)):
        for x, name in ((-1, "l"), (1, "r")):
            bone = "wheel_%s_%d" % (name, i)
            if i == 0:
                wheel(m, (x * 0.86, r, z), x, paint, bone)
            else:
                wheel(m, (x * 0.98, r, z), x, paint, bone)
                inner_tyre(m, (x * 0.695, r, z), bone)
    return m


def spare(m, at, paint):
    """The spare wheel stands across the truck, its rim towards the bed."""
    s = Model({})
    inner_tyre(s, (0, 0, 0), "body", 0.475)
    s.tube([(-0.127, 0, 0), (0.127, 0, 0)], 0.26, shade(paint, -0.1), "body", 9)
    for part in s.parts:
        m.add([Vector((-v.z, v.y, v.x)) + Vector(at) for v in part.verts], part.faces, part.colors, "body", 0.0)


def enemy_truck():
    r = 0.475
    m = Model(wheel_bones([(0.89, r, -1.95), (0.87, r, 1.42)]), 8)
    paint, dark, light = GREY, shade(GREY, -0.20), shade(GREY, 0.10)
    running_gear(m, paint, 0.92, -2.55, 2.70, (-1.95, 1.42), r)
    m.box((0, 0.84, -1.95), (0.70, 0.28, 1.05), shade(DARK, 0.05), "body")
    # the cab: straight sides, a crisp edge under the roof
    rings = [(0.80, 0.800, -1.31, -0.32, 0.05, 0.0), (1.55, 0.835, -1.32, -0.31, 0.06, 0.0),
             (1.76, 0.840, -1.32, -0.31, 0.06, 0.0), (2.155, 0.800, -1.165, -0.32, 0.07, 0.0),
             (2.185, 0.815, -1.190, -0.30, 0.08, 0.0), (2.285, 0.720, -1.110, -0.36, 0.10, 0.02),
             (2.345, 0.500, -0.940, -0.50, 0.10, 0.02)]
    m.loft([cab_ring(*ring) for ring in rings],
           [paint, shade(paint, 0.03), paint, dark, light, shade(paint, 0.14)], "body", jitter=0.03)
    for x in (-1, 1):
        side = lambda y, z: (x * (0.840 - 0.040 * max(0, y - 1.76) / 0.395), y, z)
        window(m, [(0, 1.785, -1.312), (x * 0.735, 1.785, -1.312), (x * 0.690, 2.125, -1.180), (0, 2.125, -1.180)],
               (0, 0.36, -0.93), 0.020, dark, GLASS, "body")
        window(m, [side(1.775, -1.22), side(1.775, -0.50), side(2.115, -0.50), side(2.115, -1.02)], (x, 0.10, 0), 0.032, dark,
               GLASS, "body")
        beam(m, [side(1.79, -0.96), side(2.10, -0.96)], 0.040, 0.040, dark, "body")
        panel(m, [side(0.84, -1.22), side(0.84, -0.42), side(1.73, -0.42), side(1.73, -1.22)], (x, 0, 0),
              shade(paint, 0.05), "body")
        beam(m, [(x * 0.862, 1.52, -0.60), (x * 0.862, 1.52, -0.45)], 0.030, 0.030, light, "body")
        m.tube([(x * 0.12, 1.795, -1.338), (x * 0.46, 1.90, -1.297)], 0.010, DARK, "body", 3)
        mirror(m, x, (x * 0.80, 1.72, -1.28), (x * 1.06, 1.93, -1.34), paint)
    window(m, [(0.22, 1.86, -0.313), (-0.22, 1.86, -0.313), (-0.22, 2.06, -0.318), (0.22, 2.06, -0.318)], (0, 0, 1), 0.03,
           dark, GLASS, "body")
    m.box((0, 2.335, -1.09), (0.24, 0.075, 0.07), paint, "body", taper=(0.8, 0.7))
    m.box((0, 2.340, -1.125), (0.18, 0.040, 0.02), shade(LAMP, -0.15), "body")
    # the angular hood and the tall pointed grille
    half = [(1.0, 0.0), (1.0, 0.82), (0.84, 0.955), (0.0, 1.0)]
    hood(m, [(-2.70, 0.385, 0.62, 1.60, 0.07, 0.08), (-2.62, 0.405, 0.62, 1.69, 0.07, 0.08),
             (-2.46, 0.430, 0.72, 1.715, 0.02, 0.02), (-1.45, 0.700, 0.80, 1.765, 0.0, 0.0),
             (-1.28, 0.760, 0.80, 1.775, 0.0, 0.0)], half, paint, 1)
    front = lambda x, y: -2.700 - 0.07 * (1 - abs(x) / 0.385) + 0.08 * (y - 0.62) / 0.98
    top = lambda x: 1.555 - 0.16 * abs(x)
    for x in (-1, 1):
        plate(m, [(0, 0.70, front(0, 0.70) - 0.006), (x * 0.33, 0.70, front(0.33, 0.70) - 0.006),
                  (x * 0.33, top(0.33), front(0.33, top(0.33)) - 0.006), (0, top(0), front(0, top(0)) - 0.006)], 0.04,
              (0, 0, -1), DARK, "body")
        for i in range(1, 6):
            px = x * i * 0.056
            beam(m, [(px, 0.70, front(px, 0.70) - 0.014), (px, top(px), front(px, top(px)) - 0.014)], 0.022, 0.035, light,
                 "body")
        beam(m, [(0, 0.68, front(0, 0.68) - 0.012), (x * 0.345, 0.68, front(0.345, 0.68) - 0.012),
                 (x * 0.345, top(0.345), front(0.345, top(0.345)) - 0.012), (0, top(0) + 0.02, front(0, 1.56) - 0.008)],
             0.060, 0.065, paint, "body")
    beam(m, [(0, 0.68, front(0, 0.68) - 0.02), (0, 1.56, front(0, 1.56) - 0.02)], 0.030, 0.045, light, "body")
    beam(m, [(0, 1.715, -2.60), (0, 1.735, -2.42)], 0.030, 0.045, light, "body")
    for x in (-0.11, 0.11):  # the lids' hinges
        beam(m, [(x, 1.712, -2.45), (x * 1.7, 1.760, -1.47)], 0.014, 0.018, dark, "body")
    beam(m, [(-0.685, 1.61, -1.46), (-0.59, 1.728, -1.46), (0, 1.775, -1.46), (0.59, 1.728, -1.46), (0.685, 1.61, -1.46)],
         0.018, 0.022, dark, "body")
    for x in (-1, 1):
        for i in range(9):
            z = -2.28 + i * 0.086
            w = 0.430 + (z + 2.46) * 0.267
            m.box((x * (w + 0.004), 1.40, z), (0.030, 0.17, 0.036), light, "body", (-10, -15 * x, 0))
        fender(m, x, [(-2.70, 0.58, 0.17), (-2.66, 0.80, 0.17), (-2.52, 1.02, 0.12), (-2.28, 1.150, 0.05),
                      (-2.02, 1.175, 0.0), (-1.76, 1.120, 0.0), (-1.50, 0.900, 0.0), (-1.27, 0.600, 0.0)], lambda z: 0.40 + max(0, z + 2.55) * 0.262, 1.13, 0.13,
               paint)
        headlight(m, (x * 0.735, 1.10, -2.66), 0.120, light)
        m.tube([(x * 0.735, 0.92, -2.56), (x * 0.735, 1.03, -2.58)], 0.030, dark, "body", 5)
        m.tube([(x * 1.04, 1.02, -2.42), (x * 1.06, 1.27, -2.46)], 0.010, dark, "body", 4)  # width marker rods
        m.tube([(x * 1.06, 1.25, -2.46), (x * 1.06, 1.28, -2.46), (x * 1.06, 1.31, -2.46)], [0.018, 0.028, 0.012], LAMP,
               "body", 6)
        hook(m, x * 0.40, 0.56, -2.86, dark)
        # a shovel along each side of the hood
        a, b = Vector((x * 0.60, 1.225, -2.35)), Vector((x * 0.80, 1.225, -1.62))
        m.tube([a, b], 0.017, shade(WOOD, -0.25), "body", 5)
        for k in (0.12, 0.75):
            m.box(a.lerp(b, k) - Vector((0, 0.03, 0)), (0.05, 0.10, 0.035), dark, "body")
        blade = b + (b - a).normalized() * 0.11
        m.box(blade, (0.15, 0.022, 0.22), GUNMETAL, "body", (0, 15 * x, 0))
        # running board with treads
        m.box((x * 0.95, 0.645, -0.80), (0.32, 0.05, 0.98), paint, "body")
        for k in range(3):
            m.box((x * (0.88 + 0.08 * k), 0.674, -0.80), (0.030, 0.014, 0.92), dark, "body")
        m.box((x * 0.80, 0.70, -0.80), (0.05, 0.22, 0.98), shade(paint, -0.08), "body")
        fender(m, x, [(0.77, 0.58, 0.0), (0.92, 0.86, 0.0), (1.13, 1.025, 0.0), (1.42, 1.080, 0.0), (1.71, 1.025, 0.0),
                      (1.92, 0.86, 0.0), (2.07, 0.58, 0.0)], lambda z: 0.60, 1.14, 0.08, paint)
        m.tube([(x * 0.86, 0.98, 2.76), (x * 0.86, 0.98, 2.80)], 0.050, TAIL_LAMP, "body", 6)
        m.box((x * 0.86, 0.98, 2.73), (0.15, 0.13, 0.06), dark, "body")
        beam(m, [(x * 0.42, 0.92, 2.62), (x * 0.42, 1.08, 2.62)], 0.08, 0.10, paint, "body")
    beam(m, [(-1.09, 0.60, -2.40), (-0.98, 0.60, -2.54), (-0.35, 0.60, -2.72), (0.35, 0.60, -2.72), (0.98, 0.60, -2.54),
             (1.09, 0.60, -2.40)], 0.20, 0.135, light, "body")
    m.box((0, 0.88, 2.68), (0.92, 0.15, 0.07), paint, "body")
    m.box((0, 0.86, 2.77), (0.22, 0.10, 0.12), GUNMETAL, "body", taper=(0.7, 1))
    m.box((0, 0.93, 2.84), (0.07, 0.16, 0.05), GUNMETAL, "body")
    m.tube([(0.42, 0.62, 2.10), (0.42, 0.60, 2.52), (0.44, 0.54, 2.66)], 0.040, shade(STEEL, -0.25), "body", 6)
    # under the bed: the spare wheel lying flat, jerrycans, tool boxes
    s = Model({})
    inner_tyre(s, (0, 0, 0), "body", 0.44, 0.22)
    for part in s.parts:
        m.add([Vector((v.y - 0.66, v.x + 0.93, v.z + 0.34)) for v in part.verts], part.faces, part.colors, "body", 0.0)
    for x in (-1, 1):
        jerrycan(m, (x * 0.88, 0.45, 0.02), x, light)
        m.box((x * 0.88, 0.46, 0.02), (0.18, 0.04, 0.36), dark, "body")
        m.box((x * 0.955, 0.65, 0.02), (0.016, 0.42, 0.045), shade(WOOD, -0.25), "body")
        m.box((x * 0.84, 0.97, 2.30), (0.42, 0.22, 0.42), paint, "body")
    m.box((0.80, 0.90, 0.42), (0.44, 0.28, 0.40), dark, "body")
    levels = [(1.190, 1.365), (1.373, 1.548), (1.556, 1.730), (1.810, 1.930), (2.010, 2.125)]
    bed(m, 1.18, -0.22, 2.74, 1.09, levels, (0.0, 0.84, 1.69, 2.52), GREY_WOOD, shade(paint, -0.25), shade(paint, -0.12), 0.060)
    wheel(m, (-0.89, r, -1.95), -1, paint, "wheel_l_0", r, 0.25)
    wheel(m, (0.89, r, -1.95), 1, paint, "wheel_r_0", r, 0.25)
    for x, bone in ((-1, "wheel_l_1"), (1, "wheel_r_1")):
        wheel(m, (x * 1.00, r, 1.42), x, paint, bone, r, 0.25)
        inner_tyre(m, (x * 0.74, r, 1.42), bone, r, 0.24)
    return m


def truck_cover():
    half = [(1.175, 1.70), (1.185, 2.10), (1.165, 2.46), (0.98, 2.74), (0.55, 2.93), (0.0, 3.00)]
    return cover(-0.03, 2.89, half, 5, OLIVE_CANVAS, shade(GUNMETAL, -0.1), 1.62, 4)


def enemy_truck_cover():
    half = [(1.190, 1.78), (1.200, 2.14), (1.190, 2.54), (1.06, 2.76), (0.58, 2.89), (0.0, 2.93)]
    return cover(-0.25, 2.77, half, 5, GREY_CANVAS, shade(WOOD, -0.3), 1.72, 6)


def bake(model):
    """The faces with soft shadows, but the glass keeps most of its light. Where two solids touch with the very same
    face, both copies go: nobody sees them, and the exporter would drop one and shift the normals of all later faces."""
    out, i = [], 0
    faces = low_poly_faces(model)
    key = lambda points: tuple(sorted(tuple(round(c, 5) for c in p) for p in points))
    count = Counter(key(points) for points, _, _ in faces)
    for part in model.parts:
        for color in part.colors:
            points, colors, weights = faces[i]
            i += 1
            if count[key(points)] > 1:
                continue
            if max(abs(a - b) for a, b in zip(color, GLASS)) < 0.03:
                colors = [tuple(a * 0.25 + b * 0.75 for a, b in zip(c, color)) for c in colors]
            out.append((points, colors, weights))
    return out


def main():
    for name, model in (("truck", truck()), ("truck_cover", truck_cover()), ("enemy_truck", enemy_truck()),
                        ("enemy_truck_cover", enemy_truck_cover())):
        write_glb(os.path.join(OUT, name + ".glb"), name, bake(model), model.bones or None)


if __name__ == "__main__":
    main()
