"""Builds trees, bushes, rocks, grass, wheat and logs in the style of the village props.

    blender -b --python-exit-code 1 -P tools/blender/nature.py

Everything stands on y = 0. These repeat hundreds of times: turn and scale the copies, they look different from
every side. wheat_patch fills 1 x 1 m and lines up with its neighbours.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

from shapes import Model, Part, rgb, shade  # noqa: E402
from street_props import MOSS, drop, lathe, save, spike, split  # noqa: E402

BARK = rgb("6b5038")
BIRCH_BARK = rgb("e2dccb")
OAK_LEAF = (rgb("3f5e30"), rgb("869545"))  # in the shade, in the light
BIRCH_LEAF = (rgb("5f7f38"), rgb("a9b455"))
SPRUCE_LEAF = (rgb("2f5038"), rgb("5f8150"))
BUSH_LEAF = (rgb("41632f"), rgb("8a9c49"))
ROCK = rgb("9a978c")
CUT = rgb("d2a76c")
GRASS = rgb("7f9244")
WHEAT = rgb("dbb354")


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def face_normal(part, face):
    a, b, c = (part.verts[i] for i in face[:3])
    return (b - a).cross(c - a).normalized()


def tuft(m, at, out, along, size, color):
    """A sprig lying on a clump like a roof tile, its crease up. Only its two upper faces: 2 triangles."""
    out, along = Vector(out).normalized(), Vector(along).normalized()
    side = along.cross(out).normalized()
    base = Vector(at) - out * size * 0.04
    tip = base + (along + out * 0.30).normalized() * size
    middle = base.lerp(tip, 0.45)
    crease = out * size * 0.10
    verts = [base + crease, middle + side * size * 0.36, tip, middle - side * size * 0.36]
    faces = [(0, 1, 2), (0, 2, 3)]
    if (verts[1] - verts[0]).cross(verts[2] - verts[0]).dot(out) < 0:
        faces = [f[::-1] for f in faces]
    m.parts.append(Part(verts, faces, [shade(color, 0.05), shade(color, -0.05)], [{"": 1.0}] * 4))


def crown(m, blobs, colors, rough=0.13, tufts=60, size=0.45):
    """Clumps of leaves: (centre, radii). Faces hidden inside a neighbour are left out; sprigs roughen the outline."""
    rng = m.rng
    middle = sum((Vector(at) for at, _ in blobs), Vector()) / len(blobs)
    low, high = min(at[1] - r[1] for at, r in blobs), max(at[1] + r[1] for at, r in blobs)
    inside = lambda p, blob, k: sum(((p[i] - blob[0][i]) / blob[1][i]) ** 2 for i in range(3)) < k * k
    for blob in blobs:
        at, r = Vector(blob[0]), blob[1]
        ball = bmesh.new()
        bmesh.ops.create_icosphere(ball, subdivisions=2, radius=1.0)
        turn = rng.random() * math.tau
        verts = []
        for v in ball.verts:
            x, z = v.co.x * math.cos(turn) - v.co.y * math.sin(turn), v.co.x * math.sin(turn) + v.co.y * math.cos(turn)
            k = 1 + rng.uniform(-rough, rough)
            y = v.co.z * (0.78 if v.co.z < 0 else 1.0)  # flatter below
            verts.append(at + Vector((x * r[0] * k, y * r[1] * k, z * r[2] * k)))
        faces = [tuple(v.index for v in f.verts) for f in ball.faces]
        ball.free()
        m.add(verts, faces, colors[0], "", jitter=0)
        part = m.parts[-1]
        tone = rng.uniform(-0.07, 0.07)
        keep = [f for f in part.faces if not any(other is not blob and all(inside(part.verts[i], other, 0.84) for i in f) for other in blobs)]
        part.faces, part.colors = keep, []
        for f in keep:
            height = (part.verts[f[0]].y - low) / (high - low)
            light = 0.42 + 0.42 * face_normal(part, f).y + 0.30 * (height - 0.5) + rng.uniform(-0.09, 0.09)
            part.colors.append(shade(mix(colors[0], colors[1], light), tone))
    area = [r[0] * r[1] for _, r in blobs]
    for i in range(tufts):
        blob = rng.choices(blobs, area)[0]
        at, r = Vector(blob[0]), blob[1]
        for _ in range(20):
            a, y = rng.uniform(0, math.tau), rng.uniform(-0.55, 0.92)
            c = math.sqrt(1 - y * y)
            d = Vector((math.cos(a) * c, y, math.sin(a) * c))
            p = at + Vector((d.x * r[0], d.y * r[1] * (0.78 if y < 0 else 1.0), d.z * r[2])) * 0.96
            if not any(other is not blob and inside(p, other, 0.98) for other in blobs):
                break
        else:
            continue
        out = Vector((d.x / r[0], d.y / r[1], d.z / r[2])).normalized()
        down = Vector((rng.uniform(-0.5, 0.5), -1, rng.uniform(-0.5, 0.5)))
        along = down - out * down.dot(out)
        height = (p.y - low) / (high - low)
        light = 0.50 + 0.40 * out.y + 0.30 * (height - 0.5) + rng.uniform(-0.16, 0.24)
        tuft(m, p, out, along, size * rng.uniform(0.75, 1.25), mix(colors[0], colors[1], light))


def crown_light(y0, y1):
    """Softly darker at the bottom of a crown and on the trunk below it."""
    return lambda p: 0.80 + 0.22 * max(0.0, min(1.0, (p.y - y0) / (y1 - y0)))


def trunk(m, points, sides, color, roots=0, flare=1.6):
    """points: (x, y, z, radius). roots: how many ridges the foot has."""
    rings = []
    for k, (x, y, z, r) in enumerate(points):
        ring = []
        for i in range(sides):
            a = math.tau * i / sides
            w = 1 + m.rng.uniform(-0.05, 0.05)
            if k == 0 and roots:
                w *= flare if i % (sides // roots) == 0 else 1.05
            ring.append((x + math.cos(a) * r * w, y, z + math.sin(a) * r * w))
        rings.append(ring)
    m.loft(rings, color, "", jitter=0.09)
    drop(m, (0, -1, 0), 0.8)


def limb(m, points, radii, color, sides=5):
    m.tube(points, radii, color, "", sides, jitter=0.08)
    part = m.parts[-1]
    part.faces, part.colors = part.faces[:-2] + part.faces[-1:], part.colors[:-2] + part.colors[-1:]


# --- trees ------------------------------------------------------------------------------------------------


def tree_oak():
    """6.4 m tall, 5 m across."""
    m = Model({}, 41)
    trunk(m, [(0, 0, 0, 0.34), (0.02, 0.45, 0, 0.25), (-0.03, 1.5, 0.03, 0.215), (0.05, 2.5, 0, 0.20), (0.05, 3.6, 0, 0.12)], 8, BARK, 4)
    for a, y, reach, rise in ((0.3, 2.0, 1.45, 1.15), (2.2, 2.25, 1.35, 1.25), (3.8, 1.85, 1.50, 1.30), (5.2, 2.4, 1.2, 1.1)):
        c, s = math.cos(a), math.sin(a)
        limb(m, [(c * 0.10, y, s * 0.10), (c * reach * 0.5, y + rise * 0.38, s * reach * 0.5), (c * reach, y + rise, s * reach)], [0.115, 0.085, 0.05], BARK)
    blobs = [((-0.15, 5.10, 0.10), (1.25, 1.15, 1.20)), ((0.85, 4.75, -0.35), (0.95, 0.90, 0.95)), ((-0.95, 4.55, -0.60), (0.95, 0.80, 0.90)),
             ((1.50, 3.95, 0.45), (1.05, 0.82, 1.00)), ((0.25, 3.95, 1.35), (1.15, 0.85, 1.05)), ((-1.45, 3.75, 0.45), (1.10, 0.78, 1.10)),
             ((-0.55, 3.85, -1.35), (1.15, 0.80, 1.05)), ((1.10, 3.70, -1.05), (1.00, 0.72, 0.95))]
    crown(m, blobs, OAK_LEAF, 0.15, 82, 0.66)
    return m, crown_light(2.8, 5.4)


def tree_birch():
    """6.7 m tall, slender, with hanging twigs."""
    m = Model({}, 77)
    spine = [(0, 0, 0, 0.150), (0.02, 0.30, 0, 0.112), (0.07, 0.80, 0, 0.104), (0.09, 0.88, 0, 0.103), (0.13, 1.50, 0.01, 0.096), (0.135, 1.60, 0.01, 0.095),
             (0.16, 2.25, 0.02, 0.088), (0.165, 2.33, 0.02, 0.087), (0.16, 3.05, 0.03, 0.078), (0.10, 4.40, 0.04, 0.056), (0.02, 5.90, 0.03, 0.02)]
    trunk(m, spine, 7, BIRCH_BARK, 0)
    part = m.parts[-1]
    for i in range(len(part.colors)):
        band = i // 7
        if band in (2, 4, 6) and i % 7 in (band % 7, (band + 3) % 7, (band + 4) % 7):
            part.colors[i] = rgb("4a4239")
        elif band == 0:
            part.colors[i] = rgb("7a6b58") if i % 2 else rgb("a0917b")
        elif band > 7:
            part.colors[i] = shade(part.colors[i], -0.15)
    for x, y, z, turn in ((0.02, 0.60, -0.104, 0), (0.14, 1.95, -0.078, 0), (0.235, 1.20, 0.0, 90), (0.16, 2.75, 0.105, 0), (0.0, 1.75, 0.03, 90)):
        m.box((x, y, z), (0.085, 0.035, 0.022), rgb("4a4239"), "", (0, turn, m.rng.uniform(-8, 8)), (0.5, 0.6))
    for a, y, reach, rise in ((0.8, 2.5, 0.85, 0.9), (2.9, 2.9, 0.80, 0.9), (4.8, 2.7, 0.85, 0.8)):
        c, s = math.cos(a), math.sin(a)
        limb(m, [(0.15 + c * 0.04, y, 0.03 + s * 0.04), (0.15 + c * reach, y + rise, s * reach)], [0.045, 0.018], shade(BIRCH_BARK, -0.18), 4)
    blobs = [((0.02, 6.00, 0.03), (0.40, 0.72, 0.40)), ((0.26, 5.25, 0.16), (0.52, 0.66, 0.50)), ((-0.24, 4.90, -0.10), (0.58, 0.78, 0.58)),
             ((0.46, 4.25, -0.26), (0.66, 0.78, 0.64)), ((-0.26, 4.05, 0.38), (0.68, 0.80, 0.66)), ((0.66, 3.45, 0.34), (0.60, 0.70, 0.58)),
             ((-0.50, 3.40, -0.36), (0.64, 0.68, 0.64))]
    crown(m, blobs, BIRCH_LEAF, 0.15, 84, 0.46)
    return m, crown_light(2.4, 5.6)


def tree_spruce():
    """7 m tall. Seven skirts of drooping branches."""
    m = Model({}, 13)
    rng = m.rng
    trunk(m, [(0, 0, 0, 0.21), (0, 0.35, 0, 0.145), (0, 1.6, 0, 0.12)], 7, BARK, 0)
    tiers = 8
    for k in range(tiers):
        t = k / (tiers - 1)
        points = (11, 11, 10, 10, 9, 8, 7, 6)[k]
        reach = 1.58 * (1 - t) ** 0.88 + 0.26
        y = 0.95 + 4.95 * t ** 0.94
        rise = 1.30 - 0.32 * t
        phase = k * 0.9
        star, under, top = [], [], []
        for i in range(points * 2):
            a = phase + math.tau * i / (points * 2) + rng.uniform(-0.04, 0.04)
            tip = i % 2 == 0
            r = reach * (rng.uniform(0.92, 1.12) if tip else 0.70)
            h = y + (rng.uniform(-0.16, 0.02) if tip else 0.17) * (1.1 - 0.5 * t)
            star.append((math.cos(a) * r, h, math.sin(a) * r))
            under.append((math.cos(a) * 0.10, y + 0.34, math.sin(a) * 0.10))
            q = 0.16 * (1 - t) + 0.012
            top.append((math.cos(a) * q, y + rise, math.sin(a) * q))
        m.loft([under, star, top], [shade(SPRUCE_LEAF[0], -0.28), SPRUCE_LEAF[0]], "", jitter=0)
        part = m.parts[-1]
        n = points * 2
        tone = 0.10 + 0.55 * t
        for i in range(n, 2 * n):
            part.colors[i] = shade(mix(SPRUCE_LEAF[0], SPRUCE_LEAF[1], tone + (0.24 if i % 2 else 0.0)), rng.uniform(-0.05, 0.06))
        part.faces, part.colors = part.faces[:2 * n], part.colors[:2 * n]
        split(m)
    return m, crown_light(0.8, 5.5)


def tree_dead():
    """4.6 m of bare wood, broken off at the top by a shell."""
    m = Model({}, 19)
    rng = m.rng
    grey = rgb("75675a")
    trunk(m, [(0, 0, 0, 0.30), (0.02, 0.40, 0.01, 0.215), (0.08, 1.4, 0.03, 0.185), (0.02, 2.5, 0.0, 0.165), (-0.05, 3.4, -0.03, 0.140)], 8, grey, 4)
    for i in range(6):
        a = i * math.tau / 6
        x, z = -0.05 + math.cos(a) * 0.075, -0.03 + math.sin(a) * 0.075
        spike(m, (x, 3.36, z), (x + math.cos(a) * 0.05 + 0.03, 3.62 + (0.62 if i == 1 else rng.uniform(0.0, 0.32)), z + math.sin(a) * 0.05), 0.15,
              shade(rgb("c79f6d"), rng.uniform(-0.2, 0.08)))

    def branch(at, way, length, radius, depth):
        bend = Vector((rng.uniform(-0.35, 0.35), rng.uniform(0.0, 0.5), rng.uniform(-0.35, 0.35)))
        elbow = at + way * length * 0.5
        end = elbow + (way + bend).normalized() * length * 0.55
        limb(m, [at, elbow, end], [radius, radius * 0.72, radius * 0.16 if depth == 0 else radius * 0.42], shade(grey, rng.uniform(-0.05, 0.12)), 5 if depth == 2 else 4 if depth else 3)
        if depth:
            for k in range(2 if depth == 2 else 2):
                side = way.cross(Vector((rng.uniform(-1, 1), 0.6, rng.uniform(-1, 1)))).normalized()
                start = elbow if k == 0 else elbow.lerp(end, 0.75)
                branch(start, (way * 0.75 + side * 0.75 + Vector((0, 0.35, 0))).normalized(), length * 0.62, radius * 0.55, depth - 1)
    for a, y, rise, length in ((0.5, 2.0, 0.75, 1.25), (2.5, 2.55, 0.85, 1.25), (4.3, 1.75, 0.55, 1.15), (5.6, 3.0, 1.0, 0.95)):
        way = Vector((math.cos(a), rise, math.sin(a))).normalized()
        branch(Vector((0.03, y, 0)) + Vector((way.x, 0, way.z)) * 0.10, way, length, 0.085, 2 if y < 2.9 else 1)
    return m, lambda p: 0.80 + 0.20 * min(1.0, p.y / 0.8)


def tree_stump():
    """0.5 m high, felled with an axe: a step and a splinter where the trunk broke off."""
    m = Model({}, 3)
    rng = m.rng
    n = 12
    rings = []
    for y, r, flare in ((0.0, 0.32, 1.65), (0.12, 0.30, 1.22), (0.27, 0.275, 1.05), (0.44, 0.27, 1.0)):
        ring = []
        for i in range(n):
            a = math.tau * i / n
            k = r * (1 + (flare - 1) * {0: 1.0, 3: 0.65, 5: 0.95, 8: 1.1, 10: 0.5}.get(i, 0.0)) * rng.uniform(0.96, 1.04)
            ring.append(Vector((math.cos(a) * k, y + (0.035 * math.sin(a) if y > 0.4 else 0), math.sin(a) * k)))
        rings.append(ring)
    top = rings[-1]
    centre = sum(top, Vector()) / n + Vector((0.02, 0, -0.01))
    rings += [[p.lerp(centre, k) + Vector((0, h, 0)) for p in top] for k, h in ((0.12, 0.004), (0.38, 0.006), (0.45, 0.005), (0.72, 0.006), (0.80, 0.005))]
    m.loft(rings, [BARK, shade(BARK, 0.06), shade(BARK, -0.04), shade(BARK, 0.15), CUT, shade(CUT, -0.20), shade(CUT, 0.08), shade(CUT, -0.18), shade(CUT, 0.05)][:len(rings) - 1],
           "", jitter=0.06)
    drop(m, (0, -1, 0), 0.8)
    for i, (x, h) in enumerate(((-0.10, 0.17), (-0.04, 0.10), (0.03, 0.14), (0.09, 0.07))):
        spike(m, (x, 0.45, 0.20 - abs(x) * 0.3), (x + 0.01, 0.46 + h, 0.215 - abs(x) * 0.3), 0.075, shade(CUT, rng.uniform(-0.12, 0.10)))
    # moss, two mushrooms and grass between the roots
    for x, z, h, r in ((0.30, -0.22, 0.11, 0.060), (0.38, -0.15, 0.075, 0.042)):
        lathe(m, (x, 0, z), [(0.016, 0), (0.013, h)], rgb("e8dcc0"), sides=5)
        lathe(m, (x, h - 0.01, z), [(r, 0), (r * 0.92, r * 0.35), (r * 0.35, r * 0.75)], rgb("b5603c"), sides=7)
    for i in range(12):
        a = i * 0.55 + 0.2
        c, s = math.cos(a), math.sin(a)
        spike(m, (c * 0.36, 0, s * 0.36), (c * 0.46, rng.uniform(0.10, 0.24), s * 0.46), 0.035, shade(GRASS, rng.uniform(-0.1, 0.15)))
    return m, lambda p: (0.86, 0.94, 0.76) if p.y < 0.06 else 1.0


def bush():
    """1.8 m across, 1.1 m high."""
    m = Model({}, 55)
    blobs = [((0.0, 0.55, 0.0), (0.62, 0.56, 0.58)), ((-0.52, 0.36, 0.12), (0.44, 0.42, 0.42)), ((0.50, 0.40, 0.08), (0.46, 0.44, 0.44)),
             ((0.08, 0.32, -0.46), (0.44, 0.38, 0.38)), ((-0.08, 0.34, 0.46), (0.42, 0.38, 0.36))]
    crown(m, blobs, BUSH_LEAF, 0.15, 80, 0.27)
    for part in m.parts:
        part.verts = [Vector((v.x, max(v.y, 0.0), v.z)) for v in part.verts]
        keep = [i for i, f in enumerate(part.faces) if any(part.verts[j].y > 0.001 for j in f)]
        part.faces, part.colors = [part.faces[i] for i in keep], [part.colors[i] for i in keep]
    return m, lambda p: 0.70 + 0.34 * min(1.0, p.y / 0.9)


# --- stones, logs and fields ------------------------------------------------------------------------------


def stone(m, at, size, points, color, mossy=0.0):
    """A boulder: the hull of random points, sunk a little into the ground."""
    rng = m.rng
    hull = bmesh.new()
    for i in range(points):
        y = 1 - 1.72 * (i + 0.5) / points
        r, a = math.sqrt(1 - y * y), i * 2.39996 + rng.uniform(-0.3, 0.3)
        k = rng.uniform(0.86, 1.08)
        # boxier than a ball
        p = [math.cos(a) * r, y, math.sin(a) * r]
        f = (sum(abs(c) ** 3.2 for c in p)) ** (-1 / 3.2) * k
        hull.verts.new((at[0] + p[0] * f * size[0], max(0.0, at[1] + p[1] * f * size[1]), at[2] + p[2] * f * size[2]))
    bmesh.ops.convex_hull(hull, input=hull.verts)
    hull.verts.index_update()
    verts = [v.co.copy() for v in hull.verts]
    faces = [tuple(v.index for v in f.verts) for f in hull.faces]
    hull.free()
    m.add(verts, faces, color, "", jitter=0.07)
    part = m.parts[-1]
    for i, f in enumerate(part.faces):
        up = face_normal(part, f).y
        part.colors[i] = shade(part.colors[i], 0.14 * max(0.0, up) - 0.05)
        if up > 0.72 and rng.random() < mossy:
            part.colors[i] = mix(part.colors[i], MOSS, 0.72)
    drop(m, (0, -1, 0))


def rock_small():
    """0.6 m across."""
    m = Model({}, 8)
    stone(m, (0, 0.10, 0), (0.26, 0.19, 0.22), 18, ROCK)
    stone(m, (0.27, 0.05, -0.12), (0.12, 0.10, 0.11), 13, shade(ROCK, 0.06))
    return m, lambda p: 0.82 + 0.20 * min(1.0, p.y / 0.2)


def rock_big():
    """2 m across and 1.1 m high: cover for one soldier."""
    m = Model({}, 34)
    stone(m, (0.0, 0.42, 0), (0.78, 0.66, 0.58), 26, ROCK, 0.7)
    stone(m, (0.72, 0.20, -0.20), (0.42, 0.40, 0.40), 20, shade(ROCK, -0.05), 0.5)
    stone(m, (-0.68, 0.14, -0.30), (0.30, 0.26, 0.28), 17, shade(ROCK, 0.06), 0.0)
    rng = m.rng
    for i in range(18):
        a = i * 0.35 + rng.uniform(-0.1, 0.1)
        c, s = math.cos(a), math.sin(a)
        r = 1 / math.sqrt((c / 0.96) ** 2 + (s / 0.58) ** 2)
        spike(m, (c * r, 0, s * r), (c * (r + 0.08), rng.uniform(0.12, 0.30), s * (r + 0.08)), 0.045, shade(GRASS, rng.uniform(-0.12, 0.15)))
    return m, lambda p: (0.76 + 0.26 * min(1.0, p.y / 0.7),) * 3


def log():
    """2 m along x, lying on the ground."""
    m = Model({}, 28)
    rng = m.rng
    n, y = 9, 0.205
    ring = lambda x, r, dy=0.0: [(x, y + dy + math.cos(math.tau * (i + 0.5) / n) * r * (1.0 if i % 2 else 0.95), math.sin(math.tau * (i + 0.5) / n) * r) for i in range(n)]
    rings = [ring(-1.0, 0.07), ring(-1.0, 0.09), ring(-1.0, 0.165), ring(-1.0, 0.185), ring(-1.0, 0.225), ring(-0.55, 0.212, 0.004), ring(-0.05, 0.216, 0.0), ring(0.40, 0.205, -0.002),
             ring(1.0, 0.195, -0.006), ring(1.0, 0.160, -0.006), ring(1.0, 0.140, -0.006), ring(1.0, 0.080, -0.006), ring(1.0, 0.060, -0.006)]
    wood = [shade(CUT, -0.22), shade(CUT, 0.06), shade(CUT, -0.15), shade(BARK, 0.12)]
    m.loft(rings, wood + [BARK, shade(BARK, 0.06), shade(BARK, -0.03), BARK] + wood[::-1], "", bottom=shade(CUT, 0.10), jitter=0.05)
    part = m.parts[-1]
    for i, f in enumerate(part.faces):
        if 4 * n <= i < 8 * n:
            part.colors[i] = shade(part.colors[i], rng.uniform(-0.12, 0.10))
            if face_normal(part, f).y > 0.3 and rng.random() < 0.6:
                part.colors[i] = mix(part.colors[i], MOSS, 0.65)
    for x, a, long, r in ((0.42, 0.75, 0.20, 0.055), (-0.48, -0.95, 0.13, 0.048)):
        way = Vector((0.35, math.cos(a), math.sin(a))).normalized()
        base = Vector((x, y, 0)) + way * 0.16
        m.tube([base, base + way * long], [r, r * 0.8], shade(BARK, 0.05), "", 6)
        m.tube([base + way * (long - 0.004), base + way * (long + 0.004)], r * 0.62, CUT, "", 6)
    for i in range(12):
        x, s = rng.uniform(-0.9, 0.9), 1 if i % 2 else -1
        spike(m, (x, 0, 0.16 * s), (x + rng.uniform(-0.05, 0.05), rng.uniform(0.10, 0.22), 0.27 * s), 0.035, shade(GRASS, rng.uniform(-0.1, 0.15)))
    return m, lambda p: 0.78 + 0.22 * min(1.0, p.y / 0.25)


def grass_tuft():
    """13 blades, 39 triangles."""
    m = Model({}, 61)
    rng = m.rng
    for i in range(13):
        a = i * 2.4
        r = 0.018 * math.sqrt(i) * 1.3
        c, s = math.cos(a), math.sin(a)
        high = 0.40 - 0.018 * i + rng.uniform(-0.04, 0.05)
        out = r + 0.05 + 0.012 * i + rng.uniform(0, 0.05)
        color = rgb("b3aa58") if i in (4, 9) else shade(GRASS, rng.uniform(-0.12, 0.16))
        spike(m, (c * r, 0, s * r), (c * out, high, s * out), 0.052, color)
    return m, lambda p: 0.62 + 0.46 * min(1.0, p.y / 0.36), None, 0.25


def wheat_patch():
    """64 stalks on 1 x 1 m, 0.9 m high, leaning in the same wind, so patches set side by side make one field."""
    m = Model({}, 90)
    rng = m.rng
    side = 8
    for i in range(side * side):
        x = (i % side + 0.5 + (0.25 if i // side % 2 else -0.25)) / side - 0.5 + rng.uniform(-0.03, 0.03)
        z = (i // side + 0.5) / side - 0.5 + rng.uniform(-0.03, 0.03)
        high = rng.uniform(0.66, 0.80)
        neck = Vector((x + 0.05 + rng.uniform(-0.05, 0.05), high, z + rng.uniform(-0.05, 0.05)))
        spike(m, (x, 0, z), neck + Vector((0, 0.04, 0)), 0.052, shade(rgb("c3a452"), rng.uniform(-0.12, 0.10)))
        nod = Vector((rng.uniform(0.02, 0.10), rng.uniform(0.20, 0.25), rng.uniform(-0.05, 0.05)))
        tip, belly = neck + nod, neck + nod * 0.38
        a = rng.uniform(0, math.tau)
        ring = [belly + Vector((math.cos(a + k * math.tau / 3), 0, math.sin(a + k * math.tau / 3))) * 0.040 for k in range(3)]
        m.add([neck, *ring, tip], [(0, 1, 2), (0, 2, 3), (0, 3, 1), (4, 2, 1), (4, 3, 2), (4, 1, 3)], shade(WHEAT, rng.uniform(-0.10, 0.18)), "")
    return m, lambda p: 0.50 + 0.52 * min(1.0, p.y / 0.70), None, 0.15


def main():
    for build in (tree_oak, tree_birch, tree_spruce, tree_dead, tree_stump, bush, rock_small, rock_big, grass_tuft,
                  wheat_patch, log):
        save(build.__name__, *build())


if __name__ == "__main__":
    main()
