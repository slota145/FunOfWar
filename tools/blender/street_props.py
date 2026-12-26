"""Builds the village street props that stand still, after docs/references/street_props.jpg.

    blender -b --python-exit-code 1 -P tools/blender/street_props.py

Everything stands on y = 0 with its middle at the origin and faces -z. The cart, the bicycle and the car are in
street_vehicles.py; nature.py borrows the helpers below.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, low_poly_faces, oval, rgb, rotation, shade, write_glb  # noqa: E402
from soldier import OUT  # noqa: E402

BOARD = rgb("96643b")
BOARD_DARK = rgb("7a4f2f")
IRON = rgb("474d55")
NAIL = rgb("5a4a3c")
STONES = [rgb("a09c90"), rgb("a89a80"), rgb("92938e"), rgb("b0a690"), rgb("9d8d75")]
MORTAR = rgb("8b8170")
STONE = rgb("aaa595")
MOSS = rgb("7d8446")
WATER = rgb("7fa9bb")
STRAW = rgb("dcb757")
ROPE = rgb("c0a06a")
LINEN = rgb("e6dfcb")
DENIM = rgb("5b7894")
AWNING = rgb("c9574a")
CREAM = rgb("ece2c8")
CLAY = rgb("bb6640")
SOIL = rgb("5a4030")
LEAF = rgb("6c8a3c")
CERAMIC = rgb("dcdcd4")


# --- helpers ----------------------------------------------------------------------------------------------


def drop(m, direction, limit=0.97):
    """Throws away the faces of the last part that look in this direction and nobody will see."""
    part, d = m.parts[-1], Vector(direction).normalized()
    if d.y < -0.9:  # undersides stay: things get rolled, thrown and looked at from below
        return
    keep = []
    for i, face in enumerate(part.faces):
        p = [part.verts[j] for j in face]
        n = sum(((p[k] - p[0]).cross(p[k + 1] - p[0]) for k in range(1, len(p) - 1)), Vector())
        if n.length == 0 or n.normalized().dot(d) < limit:
            keep.append(i)
    part.faces, part.colors = [part.faces[i] for i in keep], [part.colors[i] for i in keep]


def lathe(m, at, profile, color, bone="", sides=8, turn=(0, 0, 0), phase=0.5, **kw):
    """A solid turned around y (or around the turned axis); profile: (radius, height) from one end to the other."""
    r = rotation(turn)
    m.loft([[Vector(at) + r @ p for p in oval(h, a, a, sides=sides, phase=phase)] for a, h in profile], color, bone, **kw)


def hoop(m, at, profile, color, bone="", sides=16, turn=(0, 0, 0), phase=0.5, **kw):
    """A ring with a hole; profile: the closed outline (radius, height) of its cut. color: one, or per outline edge."""
    r, n = rotation(turn), len(profile)
    verts = [Vector(at) + r @ p for a, h in profile for p in oval(h, a, a, sides=sides, phase=phase)]
    faces = [(k * sides + i, k * sides + (i + 1) % sides, (k + 1) % n * sides + (i + 1) % sides, (k + 1) % n * sides + i)
             for k in range(n) for i in range(sides)]
    if isinstance(color, list):
        color = [c for c in color for _ in range(sides)]
    m.add(verts, faces, color, bone, **kw)


def plate(m, outline, thick, place, color, bone="", **kw):
    """A flat cut-out: outline in 2D, place(a, b, depth) puts it in the world."""
    m.loft([[Vector(place(a, b, d)) for a, b in outline] for d in (-thick / 2, thick / 2)], color, bone, **kw)


def sheet(m, place, nu, nv, thick, color, bone="", **kw):
    """Cloth: place(u, v) for u, v in 0..1 gives its middle layer; thick is measured along z."""
    grid = [Vector(place(u / nu, v / nv)) for v in range(nv + 1) for u in range(nu + 1)]
    half, count = Vector((0, 0, thick / 2)), len(grid)
    verts = [p - half for p in grid] + [p + half for p in grid]
    faces, w = [], nu + 1
    for v in range(nv):
        for u in range(nu):
            a = v * w + u
            faces += [(a, a + 1, a + w + 1, a + w), (count + a, count + a + w, count + a + w + 1, count + a + 1)]
    edge = [u for u in range(nu)] + [v * w + nu for v in range(nv)] + [nv * w + u for u in range(nu, 0, -1)] \
        + [v * w for v in range(nv, 0, -1)]
    faces += [(b, a, count + a, count + b) for a, b in zip(edge, edge[1:] + edge[:1])]
    m.add(verts, faces, color, bone, **kw)


def spike(m, base, tip, width, color, bone="", **kw):
    """A blade of grass or a straw: three thin faces that meet at the tip. Costs 3 triangles."""
    base, tip = Vector(base), Vector(tip)
    along = (tip - base).normalized()
    a = along.cross(Vector((0.3, 0.1, 0.9))).normalized() * width / 2
    b = along.cross(a).normalized() * width / 2
    m.add([base - a - b * 0.6, base + a - b * 0.6, base + b, tip], [(0, 1, 2), (0, 3, 1), (1, 3, 2), (2, 3, 0)], color, bone,
          **kw)
    part = m.parts[-1]
    keep = [i for i, f in enumerate(part.faces) if 3 in f]
    part.faces, part.colors = [part.faces[i] for i in keep], [part.colors[i] for i in keep]


def leaf(m, base, tip, width, color, bone="", fold=0.35, **kw):
    """A leaf folded along the middle: a flat tetrahedron, 4 triangles."""
    base, tip = Vector(base), Vector(tip)
    along = tip - base
    side = along.cross(Vector((0, 1, 0)))
    side = (side if side.length > 1e-4 else Vector((1, 0, 0))).normalized()
    up = side.cross(along).normalized()
    middle = base.lerp(tip, 0.42) + up * width * fold
    m.add([base, middle + side * width / 2, tip, middle - side * width / 2], [(0, 1, 2), (0, 2, 3), (0, 3, 1), (1, 3, 2)],
          color, bone, **kw)


def nail(m, at, out, size=0.011, color=NAIL, bone=""):
    """A nail head: a little four-sided pyramid, 4 triangles."""
    out = Vector(out).normalized()
    a = out.cross(Vector((0.1, 1, 0.1))).normalized() * size
    b = out.cross(a)
    at = Vector(at)
    m.add([at + a, at + b, at - a, at - b, at + out * size * 0.7], [(3, 2, 1, 0), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)],
          color, bone)
    drop(m, -out)


def split(m):
    """Cuts the quads of the last part into triangles, so that a bumpy surface shades cleanly."""
    part = m.parts[-1]
    faces, colors = [], []
    for face, color in zip(part.faces, part.colors):
        for i in range(1, len(face) - 1):
            faces.append((face[0], face[i], face[i + 1]))
            colors.append(shade(color, m.rng.uniform(-0.04, 0.04)))
    part.faces, part.colors = faces, colors


def tint(faces, factor):
    """Multiplies the corner colours by factor(point): dirt near the ground, light on top."""
    return [(points, [tuple(min(1.0, c * k) for c, k in zip(color, _triple(factor(p)))) for p, color in zip(points, colors)],
             weights) for points, colors, weights in faces]


def _triple(k):
    return k if isinstance(k, tuple) else (k, k, k)


def dirt(height=0.35, dark=0.78):
    return lambda p: dark + (1 - dark) * min(1.0, max(0.0, p.y / height))


def rough_box(m, x, y, z, color, chamfer=0.02, **kw):
    """A hewn stone between the limits (from, to), with its long edges along x cut on top."""
    ring = [(z[0], y[0]), (z[1], y[0]), (z[1], y[1] - chamfer), (z[1] - chamfer, y[1]), (z[0] + chamfer, y[1]),
            (z[0], y[1] - chamfer)]
    m.loft([[(px, b, a) for a, b in ring] for px in x], color, "", **kw)


# --- fences -----------------------------------------------------------------------------------------------


def fence():
    """2.0 m along x. Each end has half a post, so neighbours make a whole one."""
    m = Model({}, 5)
    for x in (-1, 1):
        post = [(-0.072, 0), (0.072, 0), (0.064, 1.13), (0.036, 1.17), (-0.036, 1.17), (-0.064, 1.13)]
        m.loft([[(px * x, y, z) for z, y in post] for px in (0.924, 1.0)], BOARD_DARK, "", jitter=0)
        drop(m, (0, -1, 0))
    for y in (0.30, 0.80):
        m.box((0, y, 0.018), (1.86, 0.085, 0.036), shade(BOARD, -0.16), "")
    heights = (0.98, 1.00, 1.02, 1.07, 1.10, 1.01, 1.07, 0.99, 1.02)
    for i, top in enumerate(heights):
        x, lean = -0.80 + i * 0.20, m.rng.uniform(-0.022, 0.022)
        half, low = m.rng.uniform(0.040, 0.050), m.rng.uniform(0.07, 0.11)
        slope = m.rng.choice((0.0, 0.0, 0.012, -0.012, 0.03))
        outline = [(x - half - lean, low), (x + half - lean, low), (x + half + lean, top - max(slope, 0)),
                   (x + (half * 0.1 if slope == 0.03 else -half * 0.6) + lean, top), (x - half + lean, top - abs(slope))]
        plate(m, outline, 0.030, lambda a, b, d: (a, b, -0.016 + d), shade(BOARD, m.rng.uniform(-0.12, 0.10)))
        for y in (0.30, 0.80):
            nail(m, (x + lean * (y - 0.5), y, -0.031), (0, 0, -1))
    return m, dirt(0.30, 0.74)


def stone_wall():
    """2.0 m along x, 0.90 high. The stones at the ends go on in the neighbour in every other course."""
    m = Model({}, 21)
    rng = m.rng
    rows = (0.0, 0.17, 0.325, 0.48, 0.625, 0.775)
    m.box((0, 0.387, 0), (1.99, 0.774, 0.39), MORTAR, "")
    drop(m, (0, -1, 0))
    drop(m, (0, 1, 0))
    for row in range(5):
        y0, y1 = rows[row] + (0.006 if row else 0), rows[row + 1] - 0.006
        shared = row % 2 == 0
        inner = 0.84 if shared else 0.70
        look = STONES[(row * 2) % 5]
        for x in (-1, 1):
            rings = []
            for px, k in ((inner, 0.018), (inner + 0.02, 0.0), (1.0, 0.0)) if shared else ((inner, 0.015), (0.975, 0.0), (1.0, 0.022)):
                rings.append([(px * x, y0 + k, -0.226 + k), (px * x, y0 + k, 0.226 - k), (px * x, y1 - k, 0.222 - k),
                              (px * x, y1 - k, -0.222 + k)])
            m.loft(rings, look if shared else shade(STONES[(row + (2 if x > 0 else 0)) % 5], -0.03), "",
                   jitter=0 if shared else 0.05)
        for side in (-1, 1):
            count = rng.choice((4, 5)) if shared else 4
            cuts = [-inner + 2 * inner * (i + (rng.uniform(-0.24, 0.24) if 0 < i < count else 0)) / count for i in range(count + 1)]
            for a, b in zip(cuts, cuts[1:]):
                _wall_stone(m, a + 0.007, b - 0.007, y0, y1, side)
    # the cap, wider than the wall; the joint between two walls runs through the middle of a cap stone
    cuts = (-1.0, -0.80, -0.46, -0.13, 0.19, 0.50, 0.81, 1.0)
    for i, (a, b) in enumerate(zip(cuts, cuts[1:])):
        end = i in (0, 6)
        up = 0 if end else rng.uniform(-0.010, 0.008)
        rough_box(m, (a + (0 if i == 0 else 0.006), b - (0 if i == 6 else 0.006)), (0.772, 0.900 + up), (-0.262, 0.262),
                  shade(STONES[0] if end else STONES[rng.choice((0, 0, 2, 3))], 0.02), 0.024, jitter=0 if end else 0.05)
    # weeds along the foot
    for side in (-1, 1):
        for _ in range(4):
            x = rng.uniform(-0.85, 0.85)
            for i in range(4):
                bx = x + rng.uniform(-0.08, 0.08)
                spike(m, (bx, 0, 0.225 * side), (bx + rng.uniform(-0.06, 0.06), rng.uniform(0.07, 0.17), (0.25 + rng.uniform(0, 0.05)) * side),
                      0.030, shade(MOSS, rng.uniform(-0.1, 0.15)))

    def look(p):
        k = max(0.0, 1 - p.y / 0.26)
        return (1 - 0.32 * k, 1 - 0.17 * k, 1 - 0.46 * k)
    return m, look


def _wall_stone(m, x0, x1, y0, y1, side):
    """A field stone: a six-sided pillow standing out of the mortar."""
    rng = m.rng
    corners = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
    cut = {0, 2} if rng.random() < 0.5 else {1, 3}
    ring = []
    for i, (x, y) in enumerate(corners):
        if i in cut:
            fx, fy = (x1 - x0) * rng.uniform(0.12, 0.27), (y1 - y0) * rng.uniform(0.22, 0.42)
            sx, sy = (1 if x == x0 else -1), (1 if y == y0 else -1)
            pair = [(x, y + fy * sy), (x + fx * sx, y)]
            ring += pair if i in (0, 2) else pair[::-1]
        else:
            ring.append((x + (0.012 if x == x0 else -0.012), y + (0.008 if y == y0 else -0.008)))
    mx, my = (x0 + x1) / 2, (y0 + y1) / 2
    out = 0.226 + rng.uniform(-0.006, 0.014)
    k = 1 - 0.020 / ((x1 - x0) / 2), 1 - 0.020 / ((y1 - y0) / 2)
    m.loft([[(x, y, 0.193 * side) for x, y in ring],
            [(mx + (x - mx) * k[0], my + (y - my) * k[1], (out + rng.uniform(-0.006, 0.006)) * side) for x, y in ring]],
           shade(rng.choice(STONES), rng.uniform(-0.08, 0.08)), "")
    drop(m, (0, 0, -side))


# --- street furniture -------------------------------------------------------------------------------------


def street_lamp():
    """The light goes at (0, 2.80, 0), inside the glass."""
    m = Model({}, 4)
    lathe(m, (0, 0, 0), [(0.200, 0), (0.200, 0.075), (0.170, 0.100), (0.165, 0.150), (0.120, 0.240), (0.098, 0.620),
                         (0.120, 0.645), (0.120, 0.700), (0.080, 0.735), (0.068, 0.900), (0.050, 0.940), (0.040, 2.240),
                         (0.066, 2.265), (0.066, 2.310), (0.038, 2.350), (0.038, 2.440), (0.066, 2.500), (0.100, 2.560),
                         (0.100, 2.585)],
          [shade(IRON, k) for k in (-0.05, 0.06, -0.05, 0.04, 0, 0.08, 0, 0.08, 0, 0.04, 0, 0.08, 0.02, 0.06, 0, 0.05, 0.03, 0)])
    drop(m, (0, -1, 0))
    # the ladder bar and its two scrolls
    m.tube([(-0.235, 2.20, 0), (0.235, 2.20, 0)], 0.017, IRON, "", 6)
    for x in (-1, 1):
        m.tube([(0.225 * x, 2.20, 0), (0.245 * x, 2.20, 0), (0.295 * x, 2.20, 0)], [0.020, 0.034, 0.004], shade(IRON, 0.05), "", 6)
        curl = [(0.036, 2.02), (0.075, 2.09), (0.135, 2.13), (0.172, 2.10), (0.160, 2.055), (0.128, 2.065)]
        m.tube([(px * x, y, 0) for px, y in curl], 0.011, IRON, "", 4)
    # the lantern: four panes that open upwards, a frame and a roof
    low, high, y0, y1 = 0.088, 0.168, 2.590, 2.960
    lathe(m, (0, 0, 0), [(low * 1.36, y0), (high * 1.36, y1)], rgb("f3e6bd"), sides=4, jitter=0.03)
    drop(m, (0, -1, 0))
    drop(m, (0, 1, 0))
    for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        m.tube([(a * low, y0, b * low), (a * high, y1, b * high)], 0.014, IRON, "", 4)
        c, d = -b, a
        for r, y in ((low + 0.002, y0 + 0.006), (high, y1 - 0.004)):
            m.tube([(a * r, y, b * r), (c * r, y, d * r)], 0.014, IRON, "", 4)
        r = 0.5 * (low + high)
        for t0, t1 in ((0.0, 1.0),):
            m.tube([((a + c) / 2 * (low + (high - low) * t), y0 + (y1 - y0) * t, (b + d) / 2 * (low + (high - low) * t))
                    for t in (t0, t1)], 0.006, IRON, "", 3)
    lathe(m, (0, 0, 0), [(0.285, 2.955), (0.290, 2.985), (0.205, 3.060), (0.125, 3.115), (0.105, 3.120), (0.105, 3.160),
                         (0.120, 3.170), (0.040, 3.215)], [shade(IRON, k) for k in (0.1, 0, 0.06, -0.05, -0.1, 0.1, 0.05)], sides=4)
    lathe(m, (0, 0, 0), [(0.022, 3.205), (0.022, 3.235), (0.045, 3.265), (0.036, 3.295), (0.005, 3.375)], IRON, sides=6)
    return m, dirt(0.25, 0.80)


def bench():
    """Seat for people who look towards -z."""
    m = Model({}, 8)
    for x in (-0.60, 0.60):
        bar = (0.013, 0.024)
        path = lambda pts, r=bar, sides=4: m.tube([(x, y, z) for z, y in pts], r, IRON, "", sides)
        path([(-0.285, 0.03), (-0.225, 0.13), (-0.125, 0.235), (0.02, 0.27), (0.125, 0.215), (0.205, 0.11), (0.255, 0.03)],
             (0.024, 0.024), 6)
        path([(-0.255, 0.405), (0.155, 0.405)], (0.026, 0.020))
        path([(-0.150, 0.215), (-0.195, 0.30), (-0.225, 0.40)], (0.022, 0.020))
        path([(0.070, 0.25), (0.135, 0.41), (0.205, 0.68), (0.268, 0.93), (0.300, 0.955), (0.315, 0.93)], (0.024, 0.021))
        for z in (-0.290, 0.260):
            m.box((x, 0.018, z), (0.078, 0.036, 0.095), shade(IRON, 0.05), "", taper=(0.75, 0.7))
            drop(m, (0, -1, 0))
    for i, z in enumerate((-0.215, -0.095, 0.025)):
        m.box((0, 0.442, z), (1.74, 0.036, 0.105), shade(BOARD, (0.06, -0.04, 0.03)[i]), "", (-2, 0, 0))
        for x in (-0.60, 0.60):
            nail(m, (x, 0.461, z), (0, 1, 0), 0.013)
    for i, y in enumerate((0.575, 0.715, 0.855)):
        z = 0.147 + (y - 0.575) * 0.255
        m.box((0, y, z), (1.74, 0.110, 0.032), shade(BOARD, (-0.02, 0.07, 0.02)[i]), "", (14, 0, 0))
        for x in (-0.60, 0.60):
            nail(m, (x, y, z - 0.018), (0, 0.25, -1), 0.013)
    return m, dirt(0.10, 0.85)


def telegraph_pole():
    """6 m tall, the crossarm along x: wires run along z.
    Wires hang from the necks of the insulators, at x = -0.62, -0.36, 0.36 and 0.62, y = 5.60, z = -0.13."""
    m = Model({}, 12)
    rings = []
    for y, r, x in ((0, 0.140, 0), (0.9, 0.126, 0.006), (2.5, 0.116, -0.008), (4.2, 0.106, 0.006), (5.80, 0.098, 0), (5.86, 0.070, 0)):
        rings.append(oval(y, r, r, x, 0, 8))
    m.loft(rings, [shade(BOARD, k) for k in (-0.24, -0.12, -0.17, -0.08, 0.10)], "", jitter=0.07)
    drop(m, (0, -1, 0))
    # cracks in the old wood
    for a, y, h in ((0.3, 3.1, 0.5), (2.1, 1.7, 0.6), (3.9, 4.6, 0.4), (5.0, 2.2, 0.7), (4.4, 0.9, 0.4)):
        r = 0.112 + (1.2 - y) * 0.003
        m.box((math.cos(a) * r, y, math.sin(a) * r), (0.012, h, 0.012), shade(BOARD_DARK, -0.35), "", (0, -math.degrees(a), 0),
              (0.2, 0.2))
    m.box((0, 5.36, -0.130), (1.52, 0.115, 0.095), shade(BOARD, 0.02), "")
    m.box((0, 5.36, -0.070), (0.16, 0.15, 0.06), IRON, "")
    for x in (-1, 1):
        m.tube([(0.47 * x, 5.33, -0.186), (0.04 * x, 4.92, -0.125)], (0.007, 0.018), IRON, "", 4)
        nail(m, (0.47 * x, 5.335, -0.190), (0, 0, -1), 0.02, shade(IRON, 0.2))
        for px in (0.36, 0.62):
            at = (px * x, 0, -0.130)
            m.tube([(at[0], 5.41, at[2]), (at[0], 5.49, at[2])], 0.011, IRON, "", 5)
            lathe(m, at, [(0.048, 5.475), (0.054, 5.500), (0.050, 5.550), (0.030, 5.565), (0.030, 5.590), (0.042, 5.605),
                          (0.036, 5.640), (0.014, 5.655)], [CERAMIC, CERAMIC, shade(CERAMIC, 0.4), shade(CERAMIC, -0.2),
                          shade(CERAMIC, -0.1), CERAMIC, shade(CERAMIC, 0.4)], sides=7)
    m.tube([(0, 4.90, -0.095), (0, 4.90, -0.135)], 0.030, IRON, "", 6)
    # climbing irons, left and right in turn
    for i in range(7):
        x, y = (1 if i % 2 else -1), 1.75 + i * 0.42
        m.tube([(0.09 * x, y, 0), (0.215 * x, y, 0), (0.222 * x, y + 0.06, 0)], 0.012, IRON, "", 4)
    return m, dirt(0.7, 0.70)


def signpost():
    m = Model({}, 14)
    m.loft([[(sx * w, y, sz * w) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            for y, w in ((0, 0.068), (1.2, 0.060), (2.34, 0.054), (2.39, 0.030))], [BOARD_DARK, shade(BOARD, -0.15), shade(BOARD, 0.08)], "")
    drop(m, (0, -1, 0))
    for y, way, length, turn, tilt in ((2.12, 1, 0.80, 8, 5), (1.76, -1, 0.80, -8, -5), (1.38, -1, 0.78, 14, 5)):
        r = rotation((0, turn, tilt * way))
        outline = [(-0.13, -0.100), (length - 0.16, -0.105), (length - 0.005, 0.005), (length - 0.15, 0.108), (-0.13, 0.100),
                   (-0.14, 0.02)]
        place = lambda a, b, d: Vector((0, y, 0)) + r @ Vector((a * way, b, -0.082 + d))
        plate(m, outline, 0.036, place, shade(BOARD, m.rng.uniform(-0.03, 0.12)))
        # a carved groove instead of a name
        m.ribbon([place(a, -0.002, -0.018) for a in (0.09, length - 0.25)], [r @ Vector((0, 0, -1))] * 2, 0.016, 0.003, BOARD_DARK, "")
        for b in (-0.05, 0.05):
            nail(m, place(0.0, b, -0.018), r @ Vector((0, 0, -1)), 0.014)
    # a little earth and grass around the foot
    lathe(m, (0, 0, 0), [(0.20, 0), (0.12, 0.045)], rgb("7a5a3a"), sides=7)
    drop(m, (0, -1, 0))
    for i in range(7):
        a = i * 0.93
        spike(m, (math.cos(a) * 0.14, 0, math.sin(a) * 0.14), (math.cos(a) * 0.22, m.rng.uniform(0.10, 0.2), math.sin(a) * 0.22), 0.03, MOSS)
    return m, dirt(0.5, 0.80)


# --- the fountain -----------------------------------------------------------------------------------------


def _octagon_blocks(m, inner, outer, y0, y1, chamfer, gap=0.010):
    """Dressed stones on an octagon, two to a side. Their inner side shows only above the water."""
    for i in range(8):
        a, b = math.tau * (i - 0.5) / 8, math.tau * (i + 0.5) / 8
        along = Vector((math.cos(b) - math.cos(a), 0, math.sin(b) - math.sin(a))).normalized()
        for t0, t1 in ((0.0, 0.5), (0.5, 1.0)):
            ring = lambda r, y, k: [Vector((math.cos(a), 0, math.sin(a))).lerp(Vector((math.cos(b), 0, math.sin(b))), t) * r
                                    + along * g + Vector((0, y, 0)) for t, g in ((t0, gap / 2 + k), (t1, -gap / 2 - k))]
            section = [(inner, y0), (outer, y0), (outer, y1 - chamfer), (outer - chamfer, y1), (inner, y1)]
            pairs = [ring(r, y, 0) for r, y in section]
            m.loft([[p[0] for p in pairs], [p[1] for p in pairs]], shade(m.rng.choice((STONE, STONES[3], STONES[0])),
                                                                         m.rng.uniform(-0.04, 0.10)), "")
            drop(m, (0, -1, 0))
            if y0 == 0:
                drop(m, (-math.cos((a + b) / 2), 0, -math.sin((a + b) / 2)))


def fountain():
    """2.5 m across; the water lies at y = 0.46."""
    m = Model({}, 6)
    lathe(m, (0, 0, 0), [(1.10, 0.10), (1.10, 0.48)], STONE, sides=8, jitter=0.07)
    drop(m, (0, -1, 0))
    drop(m, (0, 1, 0))
    _octagon_blocks(m, 1.00, 1.32, 0.0, 0.170, 0.030)
    _octagon_blocks(m, 0.885, 1.165, 0.455, 0.590, 0.025)
    hoop(m, (0, 0, 0), [(0.90, 0.36), (0.90, 0.50), (0.93, 0.50), (0.93, 0.36)], shade(STONE, -0.25), sides=8)
    m.parts[-1].faces, m.parts[-1].colors = m.parts[-1].faces[:8], m.parts[-1].colors[:8]
    # water with a lighter ring where each jet falls
    lathe(m, (0, 0, 0), [(0.92, 0.44), (0.92, 0.46)], WATER, sides=8, jitter=0)
    drop(m, (0, -1, 0))
    lathe(m, (0, 0, 0), [(0.330, 0.40), (0.330, 0.600), (0.270, 0.660), (0.215, 0.690), (0.200, 1.270), (0.245, 1.310),
                         (0.245, 1.345), (0.300, 1.395), (0.300, 1.480), (0.250, 1.520), (0.170, 1.570), (0.170, 1.620),
                         (0.085, 1.665), (0.085, 1.700)],
          [STONE, shade(STONE, 0.1), shade(STONE, -0.05), STONES[3], shade(STONE, -0.1), STONE, shade(STONE, 0.08), STONE,
           shade(STONE, 0.12), shade(STONE, 0.05), STONE, shade(STONE, 0.08), shade(STONE, -0.1)], sides=8, jitter=0.06)
    lathe(m, (0, 0, 0), [(0.070, 1.690), (0.128, 1.735), (0.140, 1.800), (0.105, 1.880), (0.040, 1.920)], shade(STONE, 0.06), sides=8)
    for i in range(4):
        a = math.tau * i / 4 + math.pi / 4
        c, s = math.cos(a), math.sin(a)
        at = lambda r, y: (c * r, y, s * r)
        m.tube([at(0.17, 1.10), at(0.225, 1.10)], 0.058, IRON, "", 6)
        m.tube([at(0.20, 1.10), at(0.335, 1.12), at(0.385, 1.10), at(0.405, 1.035)], [0.026, 0.024, 0.026, 0.031], shade(IRON, 0.10), "", 5)
        m.tube([at(0.265, 1.10), at(0.268, 1.20)], 0.012, IRON, "", 3)
        side = Vector((-s, 0, c)) * 0.045
        m.tube([Vector(at(0.268, 1.205)) - side, Vector(at(0.268, 1.205)) + side], 0.014, shade(IRON, 0.15), "", 4)
        m.tube([at(0.405, 1.045), at(0.445, 0.78), at(0.470, 0.455)], [0.018, 0.016, 0.028], shade(WATER, 0.50), "", 4)
        for r, k in ((0.100, 0.30), (0.055, 0.60)):
            lathe(m, at(0.47, 0), [(r, 0.455), (r, 0.464 if r > 0.08 else 0.470)], shade(WATER, k), sides=7)
            m.parts[-1].faces, m.parts[-1].colors = m.parts[-1].faces[-1:], m.parts[-1].colors[-1:]
    return m, lambda p: (0.86, 0.90, 0.78) if p.y < 0.02 else 1.0


# --- the market -------------------------------------------------------------------------------------------


def _open_crate(m, at, size, color, turn=(0, 0, 0), bone=""):
    """An open box of four boards and a floor; returns a function that puts things inside."""
    r, at = rotation(turn), Vector(at)
    w, h, d = size
    for x in (-1, 1):
        m.box(at + r @ Vector((x * (w / 2 - 0.009), h / 2, 0)), (0.018, h, d), shade(color, 0.03 * x), bone, turn)
        drop(m, r @ Vector((0, -1, 0)))
    for z in (-1, 1):
        m.box(at + r @ Vector((0, h / 2, z * (d / 2 - 0.009))), (w - 0.03, h * 0.92, 0.018), shade(color, -0.04), bone, turn)
        drop(m, r @ Vector((0, -1, 0)))
    m.box(at + r @ Vector((0, 0.015, 0)), (w - 0.03, 0.02, d - 0.03), shade(color, -0.35), bone, turn)
    for way in ((0, -1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, 1), (0, 0, -1)):
        drop(m, r @ Vector(way))
    return lambda x, y, z: at + r @ Vector((x, y, z))


def _lump(m, at, r, color, squash=0.85, sides=6, **kw):
    """The upper half of an apple, a loaf or a head of cabbage."""
    lathe(m, at, [(r, 0), (r * 0.95, r * 0.35 * squash), (r * 0.45, r * squash)][0 if r > 0.06 else 1:], color, sides=sides, phase=m.rng.random(), **kw)
    drop(m, (0, -1, 0))


def market_stall():
    """The counter faces -z."""
    m = Model({}, 10)
    rng = m.rng
    ridge, front, back = (0.12, 2.52), (-0.98, 1.90), (0.86, 2.06)
    for x in (-1.02, 1.02):
        for z, top in ((-0.70, 1.92), (0.66, 2.09)):
            m.box((x, top / 2, z), (0.085, top, 0.085), shade(BOARD, -0.18), "")
            drop(m, (0, -1, 0))
        m.tube([(x, 1.825, -0.93), (x, 1.965, -0.60), (x, 2.17, -0.24), (x, 2.45, 0.12)], 0.030, shade(BOARD, -0.10), "", 4)
        m.tube([(x, 2.45, 0.12), (x, 2.02, 0.82)], 0.030, shade(BOARD, -0.10), "", 4)
        m.box((x, 1.90, -0.02), (0.06, 0.07, 1.36), shade(BOARD, -0.20), "")
    m.box((0, 1.86, -0.70), (2.0, 0.07, 0.06), shade(BOARD, -0.15), "")
    m.box((0, 2.02, 0.66), (2.0, 0.07, 0.06), shade(BOARD, -0.15), "")
    # the awning: stripes that sag a little, with a scalloped edge
    stripes, wide = 11, 2.48
    for i in range(stripes):
        x0, x1 = -wide / 2 + wide * i / stripes, -wide / 2 + wide * (i + 1) / stripes
        color = AWNING if i % 2 == 0 else CREAM
        slope = [ridge]
        for t in (0.35, 0.70, 1.0):
            slope.append((ridge[0] + (front[0] - ridge[0]) * t, ridge[1] + (front[1] - ridge[1]) * t - 0.085 * math.sin(math.pi * t)))
        for line in (slope, [ridge, back]):
            m.loft([[(x0, y, z), (x1, y, z), (x1, y - 0.022, z), (x0, y - 0.022, z)] for z, y in line], color, "", jitter=0.03)
        scallop = [(x0, 0.01), (x0, -0.105), (x0 + (x1 - x0) * 0.22, -0.165), (x0 + (x1 - x0) * 0.78, -0.165), (x1, -0.105), (x1, 0.01)]
        for (z, y), out in ((front, -1), (back, 1)):
            plate(m, scallop, 0.006, lambda a, b, d: (a, y + b - 0.005, z + d - out * (0.004 - b * 0.10)), shade(color, -0.04), jitter=0.02)
            m.parts[-1].faces, m.parts[-1].colors = m.parts[-1].faces[-2:], m.parts[-1].colors[-2:]
    # the counter
    for i in range(12):
        m.box((-0.935 + i * 0.17, 0.415, -0.80), (0.160, 0.83, 0.032), shade(BOARD, rng.uniform(-0.14, 0.06)), "")
        for way in ((0, -1, 0), (0, 1, 0), (0, 0, 1)):
            drop(m, way)
    m.box((0, 0.415, -0.775), (2.02, 0.83, 0.016), shade(BOARD, -0.22), "")  # the back of the planks, one face
    for way in ((0, -1, 0), (0, 1, 0), (1, 0, 0), (-1, 0, 0), (0, 0, -1)):
        drop(m, way)
    for x in (-1.0, 1.0):
        for z in (-0.695, -0.505):
            m.box((x, 0.415, z), (0.032, 0.83, 0.182), shade(BOARD, rng.uniform(-0.14, 0.02)), "")
            drop(m, (0, -1, 0))
    for i in range(3):
        m.box((0, 0.850, -0.775 + i * 0.165), (2.16, 0.042, 0.158), shade(BOARD, (0.10, 0.02, 0.07)[i]), "")
    # goods: apples, loaves, cabbages and a wooden box
    top = 0.872
    wood = rgb("b98a54")
    inside = _open_crate(m, (-0.62, top, -0.62), (0.44, 0.115, 0.32), wood, (0, 6, 0))
    for i in range(12):
        _lump(m, inside(-0.150 + i % 4 * 0.100, 0.082 + rng.uniform(0, 0.022), -0.090 + i // 4 * 0.090), 0.055,
              rng.choice((rgb("c5443a"), rgb("cf5a3f"), rgb("b83a38"))), sides=5)
    inside = _open_crate(m, (0.60, top + 0.075, -0.60), (0.50, 0.130, 0.36), wood, (-22, -4, 0))
    m.box((0.60, top + 0.055, -0.48), (0.46, 0.12, 0.05), shade(wood, -0.3), "")
    for i in range(4):
        x = -0.165 + i * 0.110
        m.tube([inside(x, 0.085, z) for z in (-0.145, -0.09, 0.09, 0.145)], [(0.022, 0.018), (0.046, 0.040), (0.046, 0.040), (0.022, 0.018)],
               shade(rgb("d39a4c"), rng.uniform(-0.1, 0.12)), "", 5)
        drop(m, (0, 0, 1), 0.5)
    for x, z, r in ((-0.10, -0.66, 0.105), (0.10, -0.57, 0.095)):
        _lump(m, (x, top, z), r, rgb("93a758"), 1.25, 7, jitter=0.09)
    # behind: a chest with two crates on it
    m.box((0.52, 0.26, 0.42), (0.72, 0.52, 0.40), shade(BOARD, -0.10), "")
    drop(m, (0, -1, 0))
    for y in (0.17, 0.35):
        m.box((0.52, y, 0.215), (0.74, 0.020, 0.012), shade(BOARD_DARK, -0.3), "")
    m.box((0.52, 0.535, 0.42), (0.78, 0.035, 0.46), shade(BOARD, 0.05), "")
    for x, turn in ((0.34, 6), (0.72, -5)):
        inside = _open_crate(m, (x, 0.552, 0.42), (0.34, 0.17, 0.34), wood, (0, turn, 0))
        m.box(inside(0, 0.075, 0), (0.29, 0.09, 0.29), rgb("8d6b3c") if x < 0.5 else rgb("b9a273"), "", (0, turn, 0), (0.7, 0.7))
    # a sack of potatoes beside it
    sack(m, (-0.52, 0, 0.36), 0.20, 0.44)
    return m, dirt(0.25, 0.80)


def sack(m, at, r, h, bone="", color=rgb("c5ad7c")):
    """A tied sack, standing."""
    lathe(m, at, [(r * 0.85, 0), (r * 1.08, h * 0.22), (r * 1.0, h * 0.55), (r * 0.62, h * 0.80), (r * 0.26, h * 0.86)], color, bone, 9, jitter=0.05)
    drop(m, (0, -1, 0))
    lathe(m, at, [(r * 0.30, h * 0.85), (r * 0.30, h * 0.89)], shade(BOARD_DARK, 0.1), bone, 6)
    lathe(m, at, [(r * 0.24, h * 0.88), (r * 0.46, h)], shade(color, 0.08), bone, 7)


# --- the yard ---------------------------------------------------------------------------------------------


def haystack():
    m = Model({}, 9)
    rng = m.rng
    m.tube([(0, 1.6, 0), (0.02, 2.62, 0.01), (0.02, 2.66, 0.01)], [0.045, 0.036, 0.024], shade(BOARD, -0.1), "", 6)
    n = 14
    # tiers from the bottom: (hem radius, hem y, shoulder radius, shoulder y, top radius, top y)
    tiers = ((1.14, 0.13, 1.09, 0.42, 0.88, 0.80), (1.11, 0.62, 0.99, 0.95, 0.72, 1.26), (0.97, 1.08, 0.82, 1.40, 0.54, 1.68),
             (0.77, 1.50, 0.60, 1.82, 0.28, 2.08), (0.50, 1.92, 0.31, 2.14, 0.05, 2.30))
    for k, (r0, y0, r1, y1, r2, y2) in enumerate(tiers):
        tone = shade(STRAW, 0.045 * k - 0.10)
        rings = []
        for r, y in ((r0 - 0.06, y0 + 0.02), (r0, y0), (r1, y1), (r2, y2)):
            rings.append(oval(y, r, r, sides=n, phase=k * 0.4))
            for q in rings[-1]:
                w = 1 + rng.uniform(-0.025, 0.025)
                q.x, q.z = q.x * w, q.z * w
        m.loft(rings, tone, "", bottom=shade(STRAW, -0.45), jitter=0.05)
        part = m.parts[-1]
        part.faces, part.colors = part.faces[n:], part.colors[n:]
        drop(m, (0, -1, 0), 0.5)
        split(m)
        # the ragged hem hangs from the edge of the tier: a front row of tufts and a darker one behind
        tufts = 3 if k < 3 else 2
        slope = Vector((r0 - r1, y0 - y1)).normalized()
        for row in (0, 1):
            for i in range(n * tufts):
                edge = lambda t: rings[1][int(t) % n].lerp(rings[1][(int(t) + 1) % n], t % 1.0)
                a, b = edge(i / tufts + row * 0.5 / tufts), edge((i + 1) / tufts + row * 0.5 / tufts - 1e-6)
                tip = a.lerp(b, rng.uniform(0.2, 0.8))
                out = Vector((tip.x, 0, tip.z)).normalized()
                long = rng.uniform(0.09, 0.24) * (0.75 if row else 1.0) * (0.8 if k > 2 else 1.0)
                tip = tip + out * (slope.x * long + rng.uniform(0.0, 0.03) - 0.02 * row) + Vector((0, slope.y * long, 0))
                tip.y = max(tip.y, 0.0)
                a, b = a - out * 0.012 * row, b - out * 0.012 * row
                back = [p - out * 0.02 for p in (a, b)]
                color = shade(tone, rng.uniform(-0.10, 0.16) - 0.16 * row)
                m.add([a, b, tip, *back], [(0, 1, 2), (1, 4, 2), (4, 3, 2), (3, 0, 2), (0, 3, 4, 1)], color, "")
                part = m.parts[-1]
                part.faces, part.colors = [part.faces[j] for j in ((0, 2) if row == 0 else (0,))], [color] * (2 if row == 0 else 1)
    # loose straws
    for i in range(26):
        a, y = i * 2.4, rng.uniform(0.35, 1.75)
        r = 1.16 - max(0.0, y - 0.3) * 0.42
        a2, long = a + rng.uniform(-0.10, 0.10), rng.uniform(0.16, 0.26)
        spike(m, (math.cos(a) * (r - 0.06), y, math.sin(a) * (r - 0.06)), (math.cos(a2) * (r + 0.09), y - long, math.sin(a2) * (r + 0.09)), 0.035,
              shade(STRAW, rng.uniform(-0.05, 0.35)))
    return m, dirt(0.5, 0.84)


def flower_pots():
    m = Model({}, 17)
    rng = m.rng

    def pot(x, z, r, h):
        lathe(m, (x, 0, z), [(r * 0.70, 0), (r * 0.94, h * 0.74), (r * 0.90, h * 0.75)], CLAY, sides=10, jitter=0.07)
        drop(m, (0, -1, 0))
        drop(m, (0, 1, 0))
        hoop(m, (x, 0, z), [(r * 1.10, h * 0.73), (r * 1.13, h), (r * 0.96, h), (r * 0.92, h * 0.73)], shade(CLAY, 0.07), sides=10)
        lathe(m, (x, 0, z), [(r * 0.97, h * 0.80), (r * 0.94, h * 0.88)], SOIL, sides=10)
        drop(m, (0, -1, 0))
        return Vector((x, h * 0.86, z))

    def flower(at, color, r=0.030):
        """Five petals around a yellow heart, looking up and out."""
        at = Vector(at)
        for i in range(5):
            a = math.tau * i / 5 + rng.random() * 0.3
            leaf(m, at, at + Vector((math.cos(a) * r, r * 0.25, math.sin(a) * r)), r * 0.95, color, fold=0.25, jitter=0.04)
        nail(m, at + Vector((0, 0.004, 0)), (0, 1, 0), r * 0.42, rgb("e3b53f"))

    # a tall plant with big leaves
    at = pot(-0.21, 0.05, 0.155, 0.29)
    for i, (dx, dz, h) in enumerate(((0.0, 0.01, 0.42), (-0.12, 0.03, 0.32), (0.12, -0.03, 0.33), (0.03, 0.10, 0.27), (-0.03, -0.10, 0.27))):
        path = [at + Vector((dx * 0.12, 0, dz * 0.12)), at + Vector((dx * 0.55, h * 0.5, dz * 0.55)), at + Vector((dx, h, dz))]
        m.tube(path, [0.008, 0.007, 0.004], shade(LEAF, -0.15), "", 3)
        for k in range(5):
            t = 0.30 + k * 0.155
            p = path[0].lerp(path[1], t * 2) if t < 0.5 else path[1].lerp(path[2], t * 2 - 1)
            a = i * 1.3 + k * 2.4
            leaf(m, p, p + Vector((math.cos(a) * 0.085, 0.035, math.sin(a) * 0.085)), 0.058, shade(LEAF, rng.uniform(-0.12, 0.18)))
        leaf(m, path[2], path[2] + Vector((dx * 0.2, 0.085, dz * 0.2)), 0.05, shade(LEAF, 0.2))
    # flowers on stems, red and white
    at = pot(0.20, 0.03, 0.145, 0.27)
    for i in range(9):
        a = i * 0.70
        leaf(m, at, at + Vector((math.cos(a) * 0.17, rng.uniform(0.06, 0.13), math.sin(a) * 0.17)), 0.07, shade(LEAF, rng.uniform(-0.1, 0.12)))
    for dx, dz, h, color in ((0, 0.02, 0.24, "d9604f"), (-0.09, -0.05, 0.16, "f1ebdc"), (0.10, 0.01, 0.18, "e27862"), (0.02, -0.09, 0.13, "f1ebdc"),
                             (-0.07, 0.08, 0.17, "d9604f")):
        p = at + Vector((dx, h, dz))
        m.tube([at + Vector((dx * 0.2, 0, dz * 0.2)), p], 0.005, shade(LEAF, -0.15), "", 3)
        flower(p, rgb(color), 0.046)
    # a low cushion of small yellow and white ones
    at = pot(0.02, -0.19, 0.115, 0.20)
    for i in range(14):
        a = i * 2.4
        r = 0.05 + 0.005 * i
        leaf(m, at + Vector((math.cos(a) * r * 0.3, 0.01, math.sin(a) * r * 0.3)),
             at + Vector((math.cos(a) * r * 1.35, 0.11 - r * 0.6, math.sin(a) * r * 1.35)), 0.055, shade(LEAF, rng.uniform(-0.15, 0.15)))
    for i in range(6):
        a = i * 1.05
        r = 0.0 if i == 0 else 0.075
        flower(at + Vector((math.cos(a) * r, 0.115 - r * 0.45, math.sin(a) * r)), rgb("f2ead6" if i % 2 else "eec15c"), 0.034)
    return m, dirt(0.06, 0.85)


def laundry_line():
    """3 m along x between the posts."""
    m = Model({}, 23)
    rng = m.rng
    for x in (-1, 1):
        lean = 0.03 * x
        m.loft([[(1.5 * x + lean * t + sx * w, y, sz * w) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                for y, w, t in ((0, 0.052, 0), (1.92, 0.046, 1), (1.96, 0.030, 1))], [shade(BOARD, -0.15), shade(BOARD, 0.05)], "")
        drop(m, (0, -1, 0))
        for y in (1.795, 1.825):
            lathe(m, (1.5 * x + lean, y, 0), [(0.070, -0.012), (0.070, 0.012)], ROPE, sides=6)
    line = lambda x: 1.66 + 0.15 * (x / 1.5) ** 2
    m.tube([(x, line(x), 0) for x in (-1.49, -1.0, -0.5, 0, 0.5, 1.0, 1.49)], 0.009, ROPE, "", 4)

    def peg(x):
        m.box((x, line(x) + 0.005, 0), (0.020, 0.085, 0.030), rgb("b07a45"), "", (0, 0, rng.uniform(-5, 5)))

    def cloth(x0, x1, length, color, wave=0.022, skew=0.0, nu=5, nv=3, flare=0.0):
        def place(u, v):
            x = x0 + (x1 - x0) * u
            wide = (u - 0.5) * flare * v
            sway = 0.05 * v * v
            hem = 0.02 * math.sin(u * 7 + x0 * 9) * v
            return (x + wide + skew * v, line(x) - 0.012 * math.sin(math.pi * u) - length * v + hem,
                    sway + wave * (0.3 + v) * math.sin(u * math.pi * 3.2 + x0 * 5))
        sheet(m, place, nu, nv, 0.010, color, jitter=0.035)

    # a shirt with short sleeves and a collar
    cloth(-1.17, -0.83, 0.52, LINEN, 0.016, flare=0.05)
    for s, x in ((-1, -1.17), (1, -0.83)):
        y = line(x)
        plate(m, [(x, y), (x + 0.02 * s, y - 0.17), (x + 0.115 * s, y - 0.205), (x + 0.155 * s, y - 0.125)], 0.026, lambda a, b, d: (a, b, 0.012 + d),
              shade(LINEN, -0.06))
    plate(m, [(-1.055, line(-1) + 0.004), (-0.945, line(-1) + 0.004), (-1.0, line(-1) - 0.085)], 0.018, lambda a, b, d: (a, b, -0.014 + d), shade(LINEN, -0.30))
    for y in (0.16, 0.25, 0.34):
        nail(m, (-1.0, line(-1) - y, -0.030), (0, 0, -1), 0.010, shade(LINEN, -0.45))
    # blue trousers
    x0, x1 = -0.62, -0.28
    m.box((-0.45, line(-0.45) - 0.105, 0.0), (0.33, 0.215, 0.050), DENIM, "", taper=(0.88, 0.6))
    m.box((-0.45, line(-0.45) - 0.012, 0.0), (0.30, 0.040, 0.046), shade(DENIM, -0.18), "")
    for s, x in ((-1, -0.533), (1, -0.367)):
        y = line(-0.45)
        m.loft([[(x + s * o + sx * w, y - d, z + sz * 0.026) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                for d, w, o, z in ((0.20, 0.083, 0, 0), (0.45, 0.070, 0.012, 0.012 * s), (0.70, 0.066, 0.020, 0.03), (0.71, 0.074, 0.020, 0.03),
                                   (0.77, 0.074, 0.022, 0.034))], [DENIM, shade(DENIM, 0.04), DENIM, shade(DENIM, 0.30)], "")
        m.box((x + 0.022 * s, line(x) - 0.085, -0.024), (0.055, 0.012, 0.012), shade(DENIM, -0.3), "", (0, 0, 35 * s))
    # a towel and a tablecloth with a red hem
    cloth(-0.10, 0.28, 0.40, shade(LINEN, 0.15), 0.024)
    cloth(0.42, 0.88, 0.62, LINEN, 0.030, skew=0.03, nu=6)
    m.parts[-1].colors[24:36] = [shade(AWNING, 0.1)] * 12
    # a pair of socks
    for x in (1.05, 1.21):
        y = line(x)
        sock = [(x - 0.036, y), (x + 0.036, y), (x + 0.036, y - 0.22), (x + 0.028, y - 0.295), (x - 0.050, y - 0.335), (x - 0.090, y - 0.305),
                (x - 0.080, y - 0.265), (x - 0.036, y - 0.21)]
        plate(m, sock, 0.030, lambda a, b, d: (a, b, 0.004 + d), rgb("7b858c"))
        m.box((x, y - 0.025, 0.004), (0.078, 0.045, 0.036), rgb("c0574a"), "")
    for x in (-1.12, -0.88, -0.57, -0.33, -0.06, 0.24, 0.47, 0.83, 1.05, 1.21):
        peg(x)
    return m, dirt(0.4, 0.82)


def without_twins(faces):
    """Two solids that touch have two faces in the same place: nobody sees them, and Blender drops one of each pair,
    which would shift the colours of all the faces after it."""
    seen = {}
    for face in faces:
        seen.setdefault(frozenset((round(p.x, 5), round(p.y, 5), round(p.z, 5)) for p in face[0]), []).append(face)
    return [same[0] for same in seen.values() if len(same) == 1]


def save(name, model, look=None, bones=None, occlusion=0.55):
    faces = without_twins(low_poly_faces(model, occlusion))
    write_glb(os.path.join(OUT, name + ".glb"), name, tint(faces, look) if look else faces, bones)


def main():
    for build in (fence, stone_wall, street_lamp, bench, haystack, telegraph_pole, market_stall, fountain, signpost,
                  flower_pots, laundry_line):
        save(build.__name__, *build())


if __name__ == "__main__":
    main()
