"""Builds the camp from docs/references/camp.jpg: tents, the field kitchen, tools and supplies.

    blender -b --python-exit-code 1 -P tools/blender/camp.py

Everything stands on y = 0 with the front towards -z. Bones: the kitchen's "lid" (hinge at the back) and "wheels",
the wheelbarrow's "wheel" and "load" (scale the load down to empty it).
"""
import math
import os
import random
import sys

from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapes import Model, Part, low_poly_faces, rgb, shade, write_glb  # noqa: E402
from soldier import BRASS, GUNMETAL, LEATHER, OUT, STEEL, WOOD  # noqa: E402
from weapons import CRATE, GREEN, ROPE, RUBBER  # noqa: E402

TENT = rgb("b09f7c")
TENT_GREEN = rgb("7c7c4c")
TIMBER = rgb("7b583c")
LUMBER = rgb("a0744a")
TIN = rgb("8d9393")
IRON = rgb("5b5f61")
RUST = rgb("6b4d3d")
SOIL = rgb("6e5236")
FUEL = rgb("5f7a48")


# --- helpers, shared with fortifications.py ---------------------------------------------------------------


def skin(m, points, color, bone, jitter=0.05):
    """Adds faces given as lists of points, turned to look away from their middle. They need not close the shape."""
    index, verts, faces, colors = {}, [], [], []
    for i, face in enumerate(points):
        ids = []
        for p in face:
            key = tuple(round(c, 5) for c in p)
            if key not in index:
                index[key] = len(verts)
                verts.append(Vector(p))
            if index[key] not in ids:
                ids.append(index[key])
        if len(ids) > 2:
            faces.append(tuple(ids))
            colors.append(color[i] if isinstance(color, list) else color)
    middle = sum(verts, Vector()) / len(verts)
    v = [p - middle for p in verts]
    if sum(v[f[0]].dot(v[f[i]].cross(v[f[i + 1]])) for f in faces for i in range(1, len(f) - 1)) < 0:
        faces = [tuple(reversed(f)) for f in faces]
    colors = [shade(c, m.rng.uniform(-jitter, jitter)) for c in colors]
    m.parts.append(Part(verts, faces, colors, [{bone: 1.0}] * len(verts)))


def lathe(m, at, axis, profile, color, bone, sides=8, caps=(True, True), closed=False, phase=0.5, **kw):
    """Turns a profile of (radius, height) around an axis ("x", "y" or "z"). color: one, or one per band."""
    u, v, w = {"x": ((0, 1, 0), (0, 0, 1), (1, 0, 0)), "y": ((0, 0, 1), (1, 0, 0), (0, 1, 0)),
               "z": ((1, 0, 0), (0, 1, 0), (0, 0, 1))}[axis]
    u, v, w = Vector(u), Vector(v), Vector(w)
    rings = [[Vector(at) + w * h + (u * math.cos(math.tau * (i + phase) / sides)
                                    + v * math.sin(math.tau * (i + phase) / sides)) * r for i in range(sides)]
             for r, h in profile]
    faces, colors = [], []
    for k in range(len(rings) if closed else len(rings) - 1):
        a, b = rings[k], rings[(k + 1) % len(rings)]
        for i in range(sides):
            j = (i + 1) % sides
            faces.append([a[i], a[j], b[j], b[i]])
            colors.append(color[k] if isinstance(color, list) else color)
    if not closed:
        if caps[0]:
            faces.append(list(reversed(rings[0])))
            colors.append(caps[0] if caps[0] is not True else colors[0])
        if caps[1]:
            faces.append(rings[-1])
            colors.append(caps[1] if caps[1] is not True else colors[-1])
    skin(m, faces, colors, bone, **kw)


def beam(m, a, b, width, height, color, bone="", caps=True, **kw):
    """A squared timber from a to b; for upright ones width is along x and height along z."""
    a, b = Vector(a), Vector(b)
    along = (b - a).normalized()
    if abs(along.y) < 0.9:
        side = along.cross(Vector((0, 1, 0))).normalized()
    else:
        side = (Vector((1, 0, 0)) - along * along.x).normalized()
    up = side.cross(along)
    s, u = side * width / 2, up * height / 2
    ends = [[p - s - u, p + s - u, p + s + u, p - s + u] for p in (a, b)]
    faces = [[ends[0][i], ends[0][(i + 1) % 4], ends[1][(i + 1) % 4], ends[1][i]] for i in range(4)]
    if caps:
        faces += [list(reversed(ends[0])), ends[1]]
    skin(m, faces, color, bone, **kw)


def wire(m, points, radius, color, bone="", sides=3, **kw):
    """A thin rope or wire: a tube without end caps."""
    points = [Vector(p) for p in points]
    rings = []
    for i, p in enumerate(points):
        along = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        if i == 0:
            side = along.cross(Vector((0, 1, 0)) if abs(along.y) < 0.9 else Vector((0, 0, 1)))
        side = (side - along * side.dot(along)).normalized()  # carried along, so that the wire does not twist
        up = side.cross(along)
        rings.append([p + (side * math.cos(math.tau * k / sides + math.pi / 2)
                           + up * math.sin(math.tau * k / sides + math.pi / 2)) * radius for k in range(sides)])
    for a, b in zip(rings, rings[1:]):
        skin(m, [[a[i], a[(i + 1) % sides], b[(i + 1) % sides], b[i]] for i in range(sides)], color, bone, **kw)


def cloth(m, faces, color, bone, inside, thick=0.024, inner=-0.35, jitter=0.05):
    """A sheet with two sides and a hem. faces: lists of points; inside: a point behind the sheet.
    color: one, or one per face; inner: how much darker the back is."""
    index, verts, ids, colors = {}, [], [], []
    for i, face in enumerate(faces):
        points = [Vector(p) for p in face]
        normal = sum(((points[k] - points[0]).cross(points[k + 1] - points[0]) for k in range(1, len(points) - 1)),
                     Vector())
        if normal.dot(sum(points, Vector()) / len(points) - Vector(inside)) < 0:
            points.reverse()
        out = []
        for p in points:
            key = tuple(round(c, 4) for c in p)
            if key not in index:
                index[key] = len(verts)
                verts.append(p)
            if index[key] not in out:
                out.append(index[key])
        if len(out) > 2:
            ids.append(tuple(out))
            colors.append(shade(color[i] if isinstance(color, list) else color, m.rng.uniform(-jitter, jitter)))
    normals = [Vector() for _ in verts]
    for f in ids:
        n = sum(((verts[f[k]] - verts[f[0]]).cross(verts[f[k + 1]] - verts[f[0]]) for k in range(1, len(f) - 1)),
                Vector()).normalized()
        for i in f:
            normals[i] += n
    normals = [n.normalized() * thick / 2 for n in normals]
    count = len(verts)
    all_verts = [v + n for v, n in zip(verts, normals)] + [v - n for v, n in zip(verts, normals)]
    edges = {(f[k], f[(k + 1) % len(f)]) for f in ids for k in range(len(f))}
    polygons = list(ids) + [tuple(count + i for i in reversed(f)) for f in ids]
    looks = colors + [shade(c, inner) for c in colors]
    for f, c in zip(ids, colors):
        for k in range(len(f)):
            a, b = f[k], f[(k + 1) % len(f)]
            if (b, a) not in edges:
                polygons.append((b, a, a + count, b + count))
                looks.append(shade(c, 0.05))
    m.parts.append(Part(all_verts, polygons, looks, [{bone: 1.0}] * len(all_verts)))


def rows_to_faces(rows, flip=0):
    """Triangles between rows of points, with the diagonals alternating like folds in canvas."""
    faces = []
    for r, (low, high) in enumerate(zip(rows, rows[1:])):
        for i in range(len(low) - 1):
            a, b, c, d = low[i], low[i + 1], high[i + 1], high[i]
            faces += [[a, b, c], [a, c, d]] if (r + i + flip) % 2 else [[a, b, d], [b, c, d]]
    return faces


def guy(m, top, ground, radius=0.012, wood=TIMBER):
    """A guy rope from top to a peg at ground."""
    top, ground = Vector(top), Vector(ground)
    lean = (ground - top)
    lean.y = 0
    lean = lean.normalized()
    knot = ground + Vector((0, 0.13, 0)) + lean * 0.035
    wire(m, [top, knot], radius, ROPE)
    m.tube([ground - lean * 0.01, ground + lean * 0.05 + Vector((0, 0.20, 0))], [0.026, 0.034], wood, "", 5)
    lathe(m, knot, "y", [(0.044, -0.018), (0.044, 0.018)], shade(ROPE, -0.1), "", 5)


def wheel(m, at, radius, width, spokes, bone, sides=12, hub=0.075, tyre=0.10, felloe=0.15):
    """A wooden wheel with an iron tyre, turning around x."""
    r1, r2, r3, w = radius, radius * (1 - tyre), radius * (1 - tyre - felloe), width / 2
    wood = rgb("8a5f3f")
    lathe(m, at, "x", [(r1, -w), (r1, w), (r2, w), (r3, w * 0.7), (r3, -w * 0.7), (r2, -w)],
          [IRON, shade(IRON, 0.08), wood, shade(wood, -0.1), wood, shade(IRON, 0.08)], bone, sides, closed=True)
    for i in range(spokes):
        a = math.tau * (i + 0.5) / spokes
        d = Vector((0, math.cos(a), math.sin(a)))
        side = Vector((0, -math.sin(a), math.cos(a)))
        at_r = lambda r, s: [Vector(at) + d * r + side * y * s + Vector((x * s, 0, 0))
                             for x, y in ((0, -1.2), (1.1, 0.8), (-1.1, 0.8))]
        a0, a1 = at_r(hub * 0.6, 0.026 * radius / 0.46), at_r(r3 + 0.01, 0.019 * radius / 0.46)
        skin(m, [[a0[k], a0[(k + 1) % 3], a1[(k + 1) % 3], a1[k]] for k in range(3)], wood, bone)
    lathe(m, at, "x", [(hub * 0.55, -w * 1.9), (hub, -w * 1.2), (hub, w * 1.2), (hub * 0.55, w * 1.9)],
          [IRON, shade(IRON, -0.12), IRON], bone, 6)


def grounded(model, floor=0.0, reach=0.35, dirt=0.20, occlusion=0.55):
    """Bakes the soft shadows and darkens everything near the ground a little."""
    out = []
    for points, colors, weights in low_poly_faces(model, occlusion):
        ks = [1 - dirt * (1 - min(1.0, max(0.0, (p.y - floor) / reach))) ** 1.5 for p in points]
        out.append((points, [tuple(c * k for c in color) for color, k in zip(colors, ks)], weights))
    return out


# --- the camp ---------------------------------------------------------------------------------------------


def field_kitchen():
    m = Model({"body": (None, (0, 0, 0)), "lid": ("body", (0, 1.235, 0.10)), "wheels": ("body", (0, 0.46, 0.10))})
    b = "body"
    dark = shade(GREEN, -0.18)
    # frame, axle and the drawbar with its foot
    beam(m, (-0.58, 0.46, 0.10), (0.58, 0.46, 0.10), 0.055, 0.055, IRON, b, False)
    for x in (-0.33, 0.33):
        beam(m, (x, 0.525, 0.64), (x, 0.525, -0.55), 0.06, 0.07, IRON, b, False)
    beam(m, (-0.45, 0.545, -0.575), (0.45, 0.545, -0.575), 0.05, 0.08, IRON, b)
    beam(m, (0, 0.545, -0.55), (0, 0.545, -1.28), 0.085, 0.085, GREEN, b)
    m.box((0, 0.545, -1.27), (0.105, 0.105, 0.09), IRON, b)
    lathe(m, (0, 0.545, -1.40), "y", [(0.085, -0.020), (0.085, 0.020), (0.042, 0.020), (0.042, -0.020)], STEEL, b, 6,
          closed=True)
    beam(m, (0, 0.52, -1.14), (0, 0.02, -1.14), 0.05, 0.05, IRON, b)
    m.box((0, 0.015, -1.14), (0.17, 0.03, 0.15), shade(IRON, 0.06), b)
    # the stove in front, the fire box with the chimney behind
    m.box((0, 0.765, -0.20), (0.86, 0.42, 0.74), GREEN, b, taper=(0.98, 0.98))
    m.box((0, 0.995, -0.20), (0.92, 0.045, 0.80), IRON, b)
    m.box((0, 0.835, 0.41), (0.86, 0.56, 0.46), GREEN, b, taper=(0.98, 0.98))
    m.box((0, 1.130, 0.41), (0.92, 0.040, 0.52), shade(GREEN, 0.04), b)
    for x in (-1, 1):
        m.box((x * 0.415, 0.765, -0.550), (0.055, 0.41, 0.055), shade(GREEN, -0.10), b)
        # mudguards
        arc = []
        for i in range(5):
            a = math.radians(10 + 160 * i / 4)
            arc.append([(x * u, 0.46 + math.sin(a) * r, 0.10 - math.cos(a) * r)
                        for u, r in ((0.44, 0.555), (0.735, 0.555), (0.735, 0.530), (0.44, 0.530))])
        m.loft(arc, shade(GREEN, 0.05), b)
        wheel(m, (x * 0.60, 0.46, 0.10), 0.46, 0.085, 9, "wheels")
    # the stove door
    m.box((0.02, 0.775, -0.580), (0.32, 0.25, 0.022), IRON, b)
    m.box((0.02, 0.775, -0.594), (0.25, 0.18, 0.014), shade(IRON, 0.10), b)
    for y in (0.71, 0.84):
        m.box((-0.125, y, -0.600), (0.10, 0.026, 0.020), STEEL, b)
    m.box((0.165, 0.775, -0.606), (0.110, 0.028, 0.030), STEEL, b, (0, 0, 14))
    # the chimney with its hat
    lathe(m, (-0.17, 1.14, 0.43), "y", [(0.125, 0), (0.085, 0.045), (0.082, 0.20), (0.082, 0.38), (0.097, 0.385), (0.097, 0.425),
                                        (0.080, 0.43), (0.080, 0.74)],
          [IRON, RUST, shade(IRON, -0.06), IRON, IRON, IRON, shade(IRON, 0.10)], b, 7, (False, shade(IRON, -0.8)))
    for i in range(3):
        a = math.tau * i / 3
        x, z = -0.17 + math.sin(a) * 0.068, 0.43 + math.cos(a) * 0.068
        beam(m, (x, 1.86, z), (x, 1.965, z), 0.018, 0.018, IRON, b, False)
    lathe(m, (-0.17, 1.96, 0.43), "y", [(0.155, 0), (0.150, 0.016), (0, 0.105)], [IRON, STEEL], b, 7, (shade(IRON, -0.4), False))
    # the pot is hollow and full of soup
    soup = rgb("b8703a")
    lathe(m, (0, 1.015, -0.20), "y", [(0.345, 0), (0.310, 0.025), (0.310, 0.205), (0.285, 0.205), (0.280, 0.13)],
          [IRON, TIN, shade(TIN, 0.1), shade(TIN, -0.3)], b, 10, (False, soup))
    for x, z, c in ((0.10, -0.28, "d9983f"), (-0.12, -0.14, "8f9a4c"), (0.02, -0.05, "d9983f")):
        m.box((x, 1.150, z), (0.06, 0.025, 0.05), rgb(c), b, (0, x * 400, 0))
    for x in (-1, 1):
        m.tube([(x * 0.30, 1.15, -0.27), (x * 0.375, 1.16, -0.26), (x * 0.375, 1.16, -0.14), (x * 0.30, 1.15, -0.13)], 0.017,
               STEEL, b, 3)
    lathe(m, (0, 1.222, -0.20), "y", [(0.325, 0), (0.325, 0.028), (0.20, 0.062), (0, 0.075)], [TIN, shade(TIN, 0.12), shade(TIN, 0.20)],
          "lid", 10, (shade(TIN, -0.3), False))
    m.tube([(-0.075, 1.28, -0.20), (-0.055, 1.335, -0.20), (0.055, 1.335, -0.20), (0.075, 1.28, -0.20)], 0.015, IRON, "lid", 3)
    # a ladle on its hook
    wire(m, [(0.452, 0.94, -0.32), (0.460, 0.66, -0.32)], 0.012, TIN, b)
    lathe(m, (0.468, 0.62, -0.32), "y", [(0.025, -0.03), (0.048, 0.03)], TIN, b, 6)
    return m


def big_tent():
    """5 x 3.6 m; a soldier walks in through the front (-z) and through the end at -x."""
    m = Model({}, 8)
    rng = random.Random(4)
    eave, foot = 1.95, 0.0
    left, right, middle = Vector((-1.2, 3.05, 0)), Vector((1.2, 3.05, 0)), Vector((0, 2.80, 0))
    # posts around the tent: (x, z, does a doorway start here)
    posts = [(-2.35, -1.55, False), (-0.95, -1.74, True), (0.30, -1.76, False), (2.35, -1.55, False), (2.52, 0.0, False),
             (2.35, 1.55, False), (0.80, 1.75, False), (-0.80, 1.75, False), (-2.35, 1.55, False), (-2.50, 0.60, True),
             (-2.50, -0.60, False)]
    ring = []  # eave points: the posts and the sagging hem between them
    for i, (x, z, door) in enumerate(posts):
        nx, nz, _ = posts[(i + 1) % len(posts)]
        ring.append((Vector((x, eave, z)), door))
        for k in ((0.5,) if door or math.dist((x, z), (nx, nz)) < 1.3 else (0.34, 0.67)):
            p = Vector((x + (nx - x) * k, eave - 0.05, z + (nz - z) * k))
            ring.append((p * 0.985 + Vector((0, p.y * 0.015, 0)), door))
    n = len(ring)

    def peak(p):
        return left if p.x < -0.75 else right if p.x > 0.75 else middle

    # roof: from the hem up to the two poles, sagging in between
    rows = [[], [], [], []]
    for k, (p, _) in enumerate(ring):
        top = peak(p)
        out = Vector((p.x, 0, p.z)).normalized()
        rows[0].append(p + out * 0.10 + Vector((0, -0.20 + rng.uniform(-0.02, 0.02), 0)))
        rows[1].append(p + out * 0.075)
        rows[2].append(p.lerp(top, 0.48 + rng.uniform(-0.05, 0.05)) + Vector((0, -0.13 + rng.uniform(-0.035, 0.035), 0)))
        rows[3].append(top)
    cloth(m, rows_to_faces([row + row[:1] for row in rows]), TENT, "", (0, 1.2, 0), 0.03, -0.42, 0.055)
    # walls, open at the doorways
    run = []
    start = next(i for i, (_, door) in enumerate(ring) if door) + 2
    for step in range(n + 1):
        i = (start + step) % n
        p, door = ring[i]
        run.append(p)
        if door or step == n:
            if len(run) > 1:
                walls = [[], [], []]
                for j, q in enumerate(run):
                    out = Vector((q.x, 0, q.z)).normalized()
                    push = rng.uniform(-0.05, 0.05) if 0 < j < len(run) - 1 else 0.02
                    walls[0].append(Vector((q.x, foot, q.z)) + out * (0.05 + push * 0.8))
                    walls[1].append(Vector((q.x, 0.95 + rng.uniform(-0.25, 0.25), q.z)) + out * push * 1.4)
                    walls[2].append(Vector((q.x, eave - 0.02, q.z)))
                cloth(m, rows_to_faces(walls, step), shade(TENT, -0.10), "", (0, 1, 0), 0.03, -0.42, 0.07)
            run = []
    # doorways: a frame, and the canvas rolled up above it
    for a, b in ((1, 2), (9, 10)):
        p, q = Vector((posts[a][0], 0, posts[a][1])), Vector((posts[b][0], 0, posts[b][1]))
        along = (q - p).normalized()
        out = Vector((along.z, 0, -along.x))
        out = out if out.dot(p + q) > 0 else -out
        for sign, s in ((1, p), (-1, q)):  # clear of the canvas, so that its baked shadow stays even
            foot_at = s + along * sign * 0.052
            beam(m, foot_at, foot_at + Vector((0, eave - 0.1, 0)), 0.075, 0.075, TIMBER)
        roll = [p.lerp(q, k) + out * 0.16 + Vector((0, eave - 0.18 - h, 0)) for k, h in ((-0.03, 0), (0.5, 0.035), (1.03, 0))]
        m.tube(roll, [0.090, 0.100, 0.090], shade(TENT, 0.08), "", 7)
        for k in (0.22, 0.78):
            c = p.lerp(q, k) + out * 0.16 + Vector((0, eave - 0.20, 0))
            m.tube([c - along * 0.02, c + along * 0.02], 0.108, shade(ROPE, -0.25), "", 7)
        for sign, s in ((-1, p), (1, q)):  # the dark spiral of the roll's end
            c = s + along * sign * 0.040 + out * 0.16 + Vector((0, eave - 0.18, 0))
            m.tube([c, c + along * sign * 0.006], 0.045, shade(TENT, -0.4), "", 6)
    # posts' tips, guy ropes and pegs
    for x, z, _ in posts:
        out = Vector((x, 0, z)).normalized()
        if abs(z) > 1.5 and abs(x) < 2:
            out = Vector((x * 0.12, 0, z)).normalized()
        top = Vector((x, eave, z)) + out * 0.05
        m.tube([top - Vector((0, 0.05, 0)), top + Vector((0, 0.17, 0))], 0.030, TIMBER, "", 5)
        guy(m, top + Vector((0, 0.08, 0)), Vector((x, 0, z)) + out * 1.0)
    for top in (left, right):
        m.tube([(top.x, 0, 0), top + Vector((0, 0.24, 0))], [0.055, 0.042], TIMBER, "", 6)
    return m


def small_tent():
    """2.1 x 2.8 m, the opening at the front (-z)."""
    m = Model({}, 5)
    rng = random.Random(9)
    zs = [-1.30, -0.62, 0.05, 0.70, 1.30]
    ridge = [1.72, 1.61, 1.57, 1.60, 1.70]
    wall, half = 0.52, 0.92
    top = [Vector((0, y, z * 1.06)) for y, z in zip(ridge, zs)]
    roof = [top]
    for s in (-1, 1):
        mid, hem = [], []
        for i, z in enumerate(zs):
            j = rng.uniform(-0.03, 0.03)
            pull = 0.03 if i in (0, 2, 4) else -0.02
            mid.append(Vector((s * 0.50, 1.02 + j, z * 1.05 + rng.uniform(-0.08, 0.08) * (0 < i < 4))))
            hem.append(Vector((s * (half + 0.12 + pull), wall - 0.05 - pull, z * 1.06)))
        roof = [hem, mid] + roof if s < 0 else roof + [mid, hem]
        side = [[Vector((s * (half + 0.03 + rng.uniform(-0.02, 0.03)), 0, z)) for z in zs],
                [Vector((s * (half - 0.04), wall + 0.11, z)) for z in zs]]
        cloth(m, rows_to_faces(side), shade(TENT_GREEN, -0.12), "", (0, 0.2, 0), 0.028, -0.45, 0.07)
        # the front: a fixed part by the wall and a flap tied back
        z = zs[0]
        edge = [Vector((s * (half + 0.03), 0, z)), Vector((s * half, wall + 0.06, z)), Vector((s * 0.48, 1.05, z)), Vector((0.02 * s, 1.60, z))]
        inner = [Vector((s * 0.62, 0, z)), Vector((s * 0.60, wall, z - 0.02)), Vector((s * 0.36, 1.02, z - 0.03)),
                 Vector((0.015 * s, 1.58, z - 0.01))]
        cloth(m, rows_to_faces([edge, inner], 1), shade(TENT_GREEN, -0.10), "", (0, 0.6, 2), 0.026, -0.45, 0.06)
        flap = [[Vector((s * 0.62, 0.02, z - 0.03)), Vector((s * 0.60, 0.58, z - 0.03)), Vector((s * 0.35, 1.04, z - 0.04)),
                 Vector((0.012 * s, 1.56, z - 0.03))],
                [Vector((s * 0.52, 0.04, z - 0.16)), Vector((s * 0.55, 0.58, z - 0.09)), Vector((s * 0.29, 1.00, z - 0.12)),
                 Vector((0.010 * s, 1.54, z - 0.04))],
                [Vector((s * 0.42, 0.03, z - 0.05)), Vector((s * 0.51, 0.58, z - 0.04)), Vector((s * 0.22, 1.02, z - 0.04)),
                 Vector((0.005 * s, 1.53, z - 0.03))]]
        cloth(m, rows_to_faces(flap), shade(TENT_GREEN, 0.06), "", (0, 0.6, 2), 0.022, -0.40, 0.06)
        m.box((s * 0.555, 0.58, z - 0.06), (0.15, 0.05, 0.11), shade(ROPE, -0.15), "")
        for i in (0, 2, 4):
            guy(m, hem[i], (s * (half + 0.72), 0, zs[i] * (1.25 if i != 2 else 1)), 0.010)
    cloth(m, rows_to_faces(roof), TENT_GREEN, "", (0, 0.2, 0), 0.028, -0.45, 0.06)
    # the closed back
    z = zs[-1]
    back = [Vector((-half - 0.03, 0, z)), Vector((-half, wall + 0.05, z)), Vector((-0.48, 1.04, z)), Vector((0, 1.68, z)), Vector((0.48, 1.04, z)),
            Vector((half, wall + 0.05, z)), Vector((half + 0.03, 0, z))]
    middle = Vector((0.05, 0.62, z + 0.05))
    cloth(m, [[middle, a, b] for a, b in zip(back, back[1:] + back[:1])], shade(TENT_GREEN, -0.08), "", (0, 0.6, 0), 0.028, -0.45, 0.06)
    # ground sheet and poles
    m.box((0, 0.012, 0), (half * 2, 0.024, 2.62), shade(TENT_GREEN, -0.45), "")
    beam(m, (0, 0, zs[0] - 0.05), (0, ridge[0] + 0.17, zs[0] - 0.05), 0.055, 0.055, TIMBER)
    beam(m, (0, 0, zs[-1] - 0.05), (0, ridge[-1] + 0.17, zs[-1] - 0.05), 0.055, 0.055, TIMBER)
    return m


def wheelbarrow():
    m = Model({"body": (None, (0, 0, 0)), "wheel": ("body", (0, 0.24, -0.72)), "load": ("body", (0, 0.40, -0.02))}, 6)
    b = "body"
    wood, dark = shade(TIMBER, 0.08), shade(TIMBER, -0.10)
    wheel(m, (0, 0.24, -0.72), 0.24, 0.065, 8, "wheel", 12, 0.045, 0.13, 0.17)
    m.tube([(-0.16, 0.24, -0.72), (0.16, 0.24, -0.72)], 0.018, IRON, b, 6)
    for x in (-1, 1):
        # the shafts run from the axle to the grips
        m.loft([[(x * (px + dx), py + dy, pz) for dx, dy in ((-0.022, -h), (0.022, -h), (0.022, h), (-0.022, h))]
                for px, py, pz, h in ((0.125, 0.24, -0.80, 0.035), (0.20, 0.33, -0.36, 0.038), (0.25, 0.40, 0.36, 0.038),
                                      (0.29, 0.56, 0.66, 0.030), (0.30, 0.58, 0.92, 0.022))], wood, b)
        beam(m, (x * 0.325, 0.62, 0.30), (x * 0.31, 0.0, 0.42), 0.045, 0.055, dark, b)
        beam(m, (x * 0.352, 0.69, 0.12), (x * 0.228, 0.36, 0.10), 0.030, 0.050, dark, b)
        beam(m, (x * 0.332, 0.69, -0.36), (x * 0.222, 0.34, -0.30), 0.030, 0.050, dark, b)
        beam(m, (x * 0.13, 0.26, -0.72), (x * 0.25, 0.66, -0.555), 0.020, 0.012, IRON, b)
        beam(m, (x * 0.30, 0.14, 0.39), (x * 0.23, 0.35, 0.02), 0.016, 0.016, IRON, b)
        lathe(m, (x * 0.155, 0.24, -0.72), "x", [(0.026, -0.014), (0.026, 0.014)], IRON, b, 6)
    beam(m, (-0.29, 0.16, 0.39), (0.29, 0.16, 0.39), 0.030, 0.035, dark, b)
    # the tray: a flared box of boards
    low = [(-0.20, -0.36), (0.20, -0.36), (0.20, 0.30), (-0.20, 0.30)]
    high = [(-0.30, -0.56), (0.30, -0.56), (0.34, 0.40), (-0.34, 0.40)]
    at = lambda i, k, t: Vector((low[i][0] + (high[i][0] - low[i][0]) * k, 0.375 + 0.33 * k, low[i][1] + (high[i][1] - low[i][1]) * k)) * 1.0
    middle = Vector((0, 0, -0.05))
    for i in range(4):
        j = (i + 1) % 4
        out = Vector(((low[i][0] + low[j][0]), 0, (low[i][1] + low[j][1]) + 0.06)).normalized() * 0.026
        for r in range(3):
            k0, k1 = r / 3 + 0.012, (r + 1) / 3 - 0.012
            outer = [at(i, k0, 0), at(j, k0, 0), at(j, k1, 0), at(i, k1, 0)]
            m.loft([outer, [p - out for p in outer]], shade(wood, (-0.05, 0.05, 0.0)[(r + i) % 3]), b)
    m.box((0, 0.375, -0.03), (0.42, 0.03, 0.68), dark, b)
    # earth
    rng = random.Random(5)
    rim = [Vector((x * 0.235 if abs(x) < 1 else x * 0.26, 0.60, z)) for x, z in
           ((-1, -0.44), (0, -0.46), (1, -0.44), (1, 0), (1, 0.34), (0, 0.35), (-1, 0.34), (-1, 0))]
    heap = [Vector((x, y, z)) for x, y, z in ((-0.12, 0.69, -0.24), (0.07, 0.75, -0.16), (0.13, 0.70, 0.12), (-0.08, 0.76, 0.08))]
    faces = [[rim[0], rim[1], heap[0]], [rim[1], heap[1], heap[0]], [rim[1], rim[2], heap[1]], [rim[2], rim[3], heap[1]],
             [rim[3], heap[2], heap[1]], [rim[3], rim[4], heap[2]], [rim[4], rim[5], heap[2]], [rim[5], heap[3], heap[2]],
             [rim[5], rim[6], heap[3]], [rim[6], rim[7], heap[3]], [rim[7], heap[0], heap[3]], [rim[7], rim[0], heap[0]],
             [heap[0], heap[1], heap[2]], [heap[0], heap[2], heap[3]]]
    faces.append(list(reversed([p - Vector((0, 0.06, 0)) for p in rim])))
    skin(m, faces, SOIL, "load", 0.12)
    for x, y, z, s in ((0.10, 0.735, -0.05, 0.10), (-0.12, 0.665, -0.33, 0.08)):
        m.box((x, y, z), (s, s * 0.7, s * 0.9), shade(SOIL, 0.10), "load", (15, x * 500, 20), (0.6, 0.6))
    return m


def hammer(m, x, y, z, turn, k=1.0):
    d = Vector((math.cos(math.radians(turn)), 0, math.sin(math.radians(turn))))
    s = Vector((-d.z, 0, d.x))
    p = Vector((x, y + 0.016, z))
    beam(m, p, p + d * 0.26 * k, 0.026, 0.020, LUMBER)
    head = p - d * 0.012 + Vector((0, 0.008, 0))
    beam(m, head - s * 0.060 * k, head + s * 0.060 * k, 0.042 * k, 0.042 * k, STEEL)


def workbench():
    """1.7 x 0.76 m, 0.86 m high; the vice is at the front (-z)."""
    m = Model({}, 7)
    y = 0.86
    for i in range(5):
        m.box((0, y - 0.03, -0.304 + i * 0.152), (1.70 - 0.02 * (i % 2), 0.06, 0.146), shade(TIMBER, (0.10, 0.02, 0.14, 0.05, 0.10)[i]), "")
    for x in (-0.70, 0.70):
        beam(m, (x, y - 0.09, -0.33), (x, y - 0.09, 0.33), 0.07, 0.07, shade(TIMBER, -0.12))
        for z in (-0.28, 0.28):
            beam(m, (x, 0, z), (x, y - 0.06, z), 0.105, 0.105, TIMBER)
        beam(m, (x, 0.235, -0.28), (x, 0.235, 0.28), 0.06, 0.08, shade(TIMBER, -0.12))
    for i in range(4):
        m.box((0, 0.29, -0.225 + i * 0.150), (1.50, 0.03, 0.140), shade(TIMBER, (0.0, 0.08, -0.04, 0.05)[i]), "")
    # the vice
    vx, vz = 0.38, -0.30
    lathe(m, (vx, y, vz + 0.06), "y", [(0.095, 0), (0.090, 0.022)], IRON, "", 8, (False, True))
    m.box((vx, y + 0.065, vz + 0.06), (0.10, 0.11, 0.14), STEEL, "", taper=(1.1, 0.8))
    m.box((vx, y + 0.105, vz + 0.035), (0.17, 0.065, 0.05), IRON, "")
    m.box((vx, y + 0.105, vz - 0.065), (0.17, 0.065, 0.05), IRON, "")
    m.box((vx, y + 0.060, vz - 0.075), (0.09, 0.09, 0.07), STEEL, "", taper=(1.2, 0.8))
    m.tube([(vx, y + 0.05, vz - 0.02), (vx, y + 0.05, vz - 0.19)], 0.018, STEEL, "", 6)
    m.tube([(vx - 0.02, y + 0.12, vz - 0.175), (vx + 0.02, y - 0.05, vz - 0.175)], 0.009, TIN, "", 4)
    # tools on the top
    hammer(m, 0.66, y, -0.18, 100)
    hammer(m, 0.02, y, -0.05, 200)
    saw = [(-0.62, 0.02), (-0.20, 0.06), (-0.20, 0.16), (-0.62, 0.07)]
    m.loft([[(x, y + h, z) for x, z in saw] for h in (0.004, 0.012)], TIN, "")
    m.loft([[(x, y + h, z) for x, z in ((-0.21, 0.04), (-0.08, 0.07), (-0.07, 0.17), (-0.21, 0.18))] for h in (0.0, 0.028)], WOOD, "")
    m.loft([[(x, y + h, z) for x, z in ((-0.17, 0.085), (-0.115, 0.095), (-0.115, 0.14), (-0.17, 0.14))] for h in (0.026, 0.030)],
           shade(WOOD, -0.55), "")
    beam(m, (-0.50, y + 0.008, -0.20), (-0.28, y + 0.008, -0.26), 0.026, 0.014, STEEL)
    for x, z in ((-0.50, -0.20), (-0.28, -0.26)):
        lathe(m, (x, y, z), "y", [(0.034, 0), (0.034, 0.018)], STEEL, "", 7, (False, shade(STEEL, 0.15)))
    # the plane
    px, pz = 0.42, 0.22
    m.box((px, y + 0.022, pz), (0.27, 0.044, 0.075), STEEL, "")
    m.box((px - 0.02, y + 0.070, pz), (0.022, 0.095, 0.055), TIN, "", (0, 0, -35))
    m.box((px + 0.085, y + 0.080, pz), (0.035, 0.085, 0.030), WOOD, "", (0, 0, -18))
    lathe(m, (px - 0.095, y + 0.044, pz), "y", [(0.012, 0), (0.024, 0.025), (0.016, 0.045)], WOOD, "", 6, (False, True))
    # and on the shelf: a tool box and a jar of nails
    m.box((-0.25, 0.365, 0.02), (0.42, 0.12, 0.24), CRATE, "")
    m.box((-0.25, 0.420, 0.02), (0.37, 0.012, 0.19), shade(CRATE, -0.55), "")
    m.tube([(-0.44, 0.40, 0.02), (-0.42, 0.52, 0.02), (-0.08, 0.52, 0.02), (-0.06, 0.40, 0.02)], 0.013, WOOD, "", 4)
    beam(m, (-0.36, 0.42, -0.02), (-0.14, 0.45, 0.06), 0.030, 0.020, STEEL)
    lathe(m, (0.25, 0.305, 0.05), "y", [(0.055, 0), (0.055, 0.11), (0.046, 0.11), (0.046, 0.09)], [TIN, TIN, TIN], "", 7,
          (False, shade(IRON, -0.3)))
    hammer(m, 0.45, 0.305, -0.10, 20)
    return m


def barrel():
    """A steel drum, 0.60 m wide and 0.88 m high."""
    m = Model({}, 11)
    body, rim = shade(GREEN, -0.06), IRON
    profile, colors = [(0.285, 0.0), (0.300, 0.012), (0.300, 0.040), (0.283, 0.052)], [rim, rim, rim]
    for y in (0.30, 0.58):
        profile += [(0.283, y - 0.026), (0.302, y - 0.010), (0.302, y + 0.010), (0.283, y + 0.026)]
        colors += [body, rim, rim, rim]
    profile += [(0.283, 0.828), (0.300, 0.840), (0.300, 0.880), (0.272, 0.880), (0.272, 0.858)]
    colors += [body, rim, rim, shade(rim, 0.12), shade(rim, -0.2)]
    lathe(m, (0, 0, 0), "y", profile, colors, "", 12, (shade(GREEN, -0.10), shade(GREEN, 0.10)), jitter=0.07)
    lathe(m, (0.14, 0.858, -0.10), "y", [(0.050, 0), (0.046, 0.020), (0.026, 0.020), (0.024, 0.030)], [STEEL, TIN, STEEL], "", 8, (False, STEEL))
    lathe(m, (-0.15, 0.858, 0.08), "y", [(0.028, 0), (0.025, 0.018)], STEEL, "", 6, (False, TIN))
    return m


def jerrycan():
    """0.35 x 0.47 x 0.17 m."""
    m = Model({}, 12)
    outline = [(-0.150, 0.0), (0.150, 0.0), (0.172, 0.025), (0.172, 0.345), (0.140, 0.395), (-0.060, 0.395), (-0.172, 0.325), (-0.172, 0.025)]
    mid = Vector((0, 0.19, 0))
    ring = lambda z, k: [(x * k, 0.19 + (y - 0.19) * (1 - (1 - k) * 0.8), z) for x, y in outline]
    seam = shade(FUEL, -0.35)
    m.loft([ring(-0.082, 0.86), ring(-0.066, 1), ring(-0.010, 1), ring(-0.006, 0.965), ring(0.006, 0.965), ring(0.010, 1), ring(0.066, 1),
            ring(0.082, 0.86)], [shade(FUEL, 0.08), FUEL, seam, seam, seam, FUEL, shade(FUEL, 0.08)], "")
    # the pressed cross on both sides
    for s in (-1, 1):
        for x, y in ((-0.118, 0.052), (0.118, 0.052), (0.110, 0.328), (-0.100, 0.300)):
            d = Vector((x, y - 0.185, 0))
            a, b = Vector((0, 0.185, s * 0.083)) + d * 0.36, Vector((0, 0.185, s * 0.083)) + d
            n = Vector((-d.y, d.x, 0)).normalized()
            m.loft([[p - n * w * 0.5 - Vector((0, 0, s * 0.004)), p + n * w * 0.5 - Vector((0, 0, s * 0.004)),
                     p + n * w * 0.3 + Vector((0, 0, s * 0.008)), p - n * w * 0.3 + Vector((0, 0, s * 0.008))]
                    for p, w in ((a, 0.034), (b, 0.034))], shade(FUEL, 0.14), "", jitter=0.03)
        m.box((0, 0.185, s * 0.083), (0.092, 0.092, 0.018), shade(FUEL, 0.14), "")
        m.box((0, 0.185, s * 0.090), (0.056, 0.056, 0.010), shade(FUEL, -0.15), "")
    # three handles and the spout
    for z in (-0.042, 0, 0.042):
        m.loft([[(x, y - 0.012, z - 0.011), (x, y + 0.012, z - 0.011), (x, y + 0.012, z + 0.011), (x, y - 0.012, z + 0.011)]
                for x, y in ((-0.050, 0.385), (-0.025, 0.452), (0.115, 0.452), (0.140, 0.385))], shade(FUEL, 0.05), "")
    beam(m, (0.045, 0.447, -0.055), (0.045, 0.447, 0.055), 0.030, 0.016, FUEL)
    d = Vector((-0.55, 0.83, 0)).normalized()
    c = Vector((-0.112, 0.362, 0))
    m.tube([c - d * 0.02, c + d * 0.040], 0.034, shade(FUEL, -0.10), "", 8)
    m.tube([c + d * 0.036, c + d * 0.066], 0.044, shade(FUEL, 0.10), "", 8)
    m.box(c + d * 0.070 + Vector((0.01, 0, 0)), (0.080, 0.012, 0.026), IRON, "", (0, 0, 33))
    return m


def planks():
    """A stack 1.8 m long along x, 0.8 m deep."""
    m = Model({}, 13)
    rng = random.Random(21)
    y = 0.0
    tones = [shade(LUMBER, k) for k in (0.10, -0.08, 0.04, -0.16, 0.0)]
    for layer in range(5):
        for x in (-0.60, 0.60):
            h = 0.075 if layer == 0 else 0.030
            z = rng.uniform(-0.01, 0.01)
            m.box((x + rng.uniform(-0.02, 0.02), y + h / 2, z), (0.085, h, 0.86), shade(LUMBER, -0.10), "")
        y += 0.075 if layer == 0 else 0.030
        for i in range(4):
            length = 1.80 + rng.uniform(-0.07, 0.05)
            m.box((rng.uniform(-0.03, 0.03), y + 0.039, -0.288 + i * 0.192 + rng.uniform(-0.01, 0.01)), (length, 0.078, 0.172), tones[rng.randrange(5)],
                  "", (0, rng.uniform(-0.7, 0.7), 0))
        y += 0.078
    for x in (-0.62, 0.58):
        m.box((x, y + 0.015, 0), (0.085, 0.030, 0.90), LUMBER, "", (0, x * 5, 0))
    m.box((0.06, y + 0.069, -0.05), (1.15, 0.075, 0.150), shade(LUMBER, 0.14), "", (0, 13, 0))
    return m


def field_radio():
    """A folding table, 1.10 x 0.62 m and 0.72 m high, with the radio facing its operator at the front (-z)."""
    m = Model({}, 14)
    y = 0.72
    for i in range(4):
        m.box((0, y - 0.018, -0.2325 + i * 0.155), (1.10, 0.036, 0.148), shade(TIMBER, (0.12, 0.02, 0.10, 0.04)[i]), "")
    for x in (-1, 1):
        beam(m, (x * 0.40, y - 0.055, -0.27), (x * 0.40, y - 0.055, 0.27), 0.05, 0.04, shade(TIMBER, -0.1))
        beam(m, (x * 0.40, 0.0, -0.29), (x * 0.40, y - 0.05, 0.24), 0.040, 0.055, TIMBER)
        beam(m, (x * 0.445, 0.0, 0.29), (x * 0.445, y - 0.05, -0.24), 0.040, 0.055, shade(TIMBER, 0.06))
        lathe(m, (x * 0.470, 0.335, 0.0), "x", [(0.018, -0.008), (0.018, 0.008)], IRON, "", 6)
    beam(m, (-0.40, 0.335, 0), (0.40, 0.335, 0), 0.045, 0.045, shade(TIMBER, -0.06))
    # the set
    c, depth = Vector((-0.10, y + 0.165, 0.08)), 0.24
    m.box(c, (0.50, 0.32, depth), GREEN, "")
    for x in (-1, 1):
        for h in (-1, 1):
            m.box(c + Vector((x * 0.232, h * 0.142, 0)), (0.052, 0.052, depth + 0.02), shade(GREEN, -0.22), "")
    front = c.z - depth / 2
    m.box((c.x, c.y, front - 0.004), (0.43, 0.25, 0.012), shade(GREEN, -0.30), "")
    dial = lambda x, h, r, color, top, deep=0.016, sides=8: lathe(
        m, (c.x + x, c.y + h, front - 0.010), "z", [(r, 0), (r * 0.9, -deep)], color, "", sides, (False, top))
    # seen from the operator +x is on the left
    dial(0.155, 0.065, 0.040, TIN, rgb("e6dcb8"), 0.010, 10)
    m.box((c.x + 0.155, c.y + 0.073, front - 0.021), (0.005, 0.030, 0.003), rgb("b5402c"), "", (0, 0, 25))
    m.box((c.x + 0.030, c.y + 0.070, front - 0.014), (0.115, 0.070, 0.012), IRON, "")
    m.box((c.x + 0.030, c.y + 0.070, front - 0.021), (0.090, 0.046, 0.004), rgb("f0dfa0"), "", jitter=0.0)
    m.box((c.x + 0.020, c.y + 0.068, front - 0.024), (0.005, 0.040, 0.003), rgb("b5402c"), "", (0, 0, -25))
    dial(-0.120, 0.060, 0.036, GUNMETAL, STEEL, 0.026)
    dial(-0.140, -0.050, 0.044, GUNMETAL, STEEL, 0.030)
    dial(-0.020, -0.050, 0.044, GUNMETAL, STEEL, 0.030)
    for x, h in ((0.165, -0.010), (0.100, -0.030), (0.165, -0.075), (0.100, -0.090)):
        dial(x, h, 0.016, GUNMETAL, BRASS, 0.018, 6)
    # handle, crank and aerial
    m.ribbon([c + Vector(p) for p in ((-0.11, 0.158, 0), (-0.09, 0.200, 0), (0, 0.215, 0), (0.09, 0.200, 0), (0.11, 0.158, 0))],
             [(-1, 0.4, 0), (-0.6, 1, 0), (0, 1, 0), (0.6, 1, 0), (1, 0.4, 0)], 0.045, 0.008, LEATHER, "")
    m.tube([c + Vector(p) for p in ((-0.25, 0.04, 0), (-0.30, 0.04, 0), (-0.31, 0.11, 0), (-0.35, 0.11, 0))], 0.010, STEEL, "", 4)
    m.tube([c + Vector((-0.335, 0.11, 0)), c + Vector((-0.405, 0.11, 0))], 0.017, GUNMETAL, "", 6)
    a = c + Vector((-0.19, 0.16, 0.06))
    lathe(m, a, "y", [(0.026, 0), (0.022, 0.03), (0.012, 0.045), (0.012, 0.09)], GUNMETAL, "", 6)
    m.tube([a + Vector((0, 0.08, 0)), a + Vector((0, 0.40, 0)), a + Vector((0.012, 0.74, 0))], [0.007, 0.005, 0.004], IRON, "", 4)
    # the carrying strap lying on the table
    strap = [(0.255, 0.08, 0), (0.285, -0.06, -0.01), (0.31, -0.150, -0.04), (0.35, -0.155, -0.16), (0.27, -0.155, -0.27), (0.10, -0.155, -0.25)]
    m.ribbon([c + Vector(p) for p in strap], [(1, 0, 0), (1, 0.2, 0), (0.7, 0.7, 0), (0, 1, 0), (0, 1, 0), (0, 1, 0)], 0.045, 0.005,
             rgb("a08a52"), "")
    # headphones with a cable to the set
    h = Vector((0.40, y, -0.13))
    band = [h + Vector((0.095 * math.cos(math.radians(a)), 0.045, 0.110 * math.sin(math.radians(a)) + 0.02)) for a in range(-20, 201, 44)]
    m.ribbon(band, [p - h - Vector((0, 0.045, 0.02)) for p in band], 0.026, 0.006, IRON, "")
    for s in (-1, 1):
        m.tube([h + Vector((s * 0.060, 0.045, -0.025)), h + Vector((s * 0.105, 0.045, -0.025))], [0.045, 0.036], GUNMETAL, "", 7)
        m.tube([h + Vector((s * 0.044, 0.045, -0.025)), h + Vector((s * 0.064, 0.045, -0.025))], 0.032, LEATHER, "", 7)
    wire(m, [h + Vector((-0.10, 0.02, -0.03)), h + Vector((-0.17, 0.006, -0.09)), h + Vector((-0.28, 0.006, -0.08)),
             (c.x + 0.10, y + 0.03, front - 0.05), (c.x + 0.10, c.y - 0.09, front - 0.02)], 0.007, GUNMETAL)
    # the operator's notes
    m.box((-0.28, y + 0.004, -0.20), (0.17, 0.008, 0.21), rgb("e4dcc2"), "", (0, 12, 0))
    m.tube([(-0.32, y + 0.014, -0.26), (-0.22, y + 0.014, -0.17)], 0.006, rgb("c8963c"), "", 4)
    return m


def stretcher():
    """2.2 m long along z, 0.58 m wide."""
    m = Model({}, 15)
    y = 0.215
    canvas = shade(TENT, 0.08)
    zs = [-0.86, -0.72, -0.45, -0.15, 0.15, 0.45, 0.72, 0.86]
    rng = random.Random(3)
    for x in (-1, 1):
        m.tube([(x * 0.265, y, -1.12), (x * 0.265, y, 1.12)], 0.023, TIMBER, "", 6)
        for s in (-1, 1):
            m.tube([(x * 0.265, y, s * 0.98), (x * 0.265, y, s * 1.12)], [0.027, 0.032], shade(TIMBER, -0.15), "", 6)
        for a, b in ((-0.87, -0.68), (-0.42, -0.06), (0.06, 0.42), (0.68, 0.87)):  # the canvas's sleeves
            m.tube([(x * 0.265, y, a), (x * 0.265, y, b)], 0.034, canvas, "", 6)
        for z in (-0.60, 0.60):
            m.tube([(x * 0.265, y, z - 0.055), (x * 0.265, y, z + 0.055)], 0.030, IRON, "", 6)
            m.tube([(x * 0.265, y - 0.02, z - 0.045), (x * 0.275, 0.012, z - 0.028), (x * 0.275, 0.012, z + 0.028), (x * 0.265, y - 0.02, z + 0.045)],
                   0.011, IRON, "", 4)
    for z in (-0.60, 0.60):
        beam(m, (-0.26, y - 0.035, z), (0.26, y - 0.035, z), 0.035, 0.016, IRON)
    rows = []
    for k, z in enumerate(zs):
        sag = 0.028 + 0.030 * (1 - abs(z) / 0.86)
        notch = 0.030 if z in (-0.45, 0.45) else 0.0
        rows.append([Vector((x * 1.0, y + 0.028 - d + rng.uniform(-0.006, 0.006), z)) for x, d in
                     ((-0.262 + notch, notch * 0.3), (-0.13, sag * 0.8), (0.02, sag), (0.14, sag * 0.8), (0.262 - notch, notch * 0.3))])
    cloth(m, rows_to_faces(rows), canvas, "", (0, -9, 0), 0.014, -0.3, 0.05)
    # a rolled blanket for a pillow
    wool = rgb("7d7f73")
    m.tube([(-0.20, y + 0.055, -0.72), (0.0, y + 0.048, -0.72), (0.20, y + 0.055, -0.72)], [(0.075, 0.055), (0.080, 0.060), (0.075, 0.055)], wool, "", 7)
    for x in (-0.11, 0.11):
        m.tube([(x - 0.014, y + 0.052, -0.72), (x + 0.014, y + 0.052, -0.72)], (0.084, 0.064), LEATHER, "", 7)
    return m


def main():
    for build in (field_kitchen, big_tent, small_tent, wheelbarrow, workbench, barrel, jerrycan, planks, field_radio, stretcher):
        model = build()
        name = build.__name__
        write_glb(os.path.join(OUT, name + ".glb"), name, grounded(model), model.bones or None)


if __name__ == "__main__":
    main()
