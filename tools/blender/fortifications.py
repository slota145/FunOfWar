"""Builds the field fortifications from docs/references/fortifications.jpg.

    blender -b --python-exit-code 1 -P tools/blender/fortifications.py

The front is towards -z and everything stands on y = 0, except trench_wall: its walls end at y = 0.25 and its floor
is at y = -1.4. sandbags_straight, barbed_wire and trench_wall are 2 m long along x and join into longer lines, also
turned by 180 degrees. sandbags_corner has its arms towards +x and +z, each 1 m long from the corner's middle, so on a
2 m grid it meets straight pieces on both ends.

Bones: the searchlight's "yoke" (turn around y) and "lamp" (turn around x, on the yoke); the trench's "ladder"
(scale it down to hide it: one ladder every few sections is enough).
"""
import math
import os
import random
import sys

from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapes import Model, low_poly_faces, rgb, shade, write_glb  # noqa: E402
from soldier import GUNMETAL, OUT, STEEL  # noqa: E402
from weapons import GREEN, ROPE  # noqa: E402
from camp import IRON, TIMBER, beam, cloth, grounded, guy, lathe, rows_to_faces, skin, wire  # noqa: E402

BAG = rgb("a89672")
ROW = 0.196  # the height of a row of sandbags
DEPTH = 0.42
PLANK = rgb("7d5d42")
RAIL = rgb("3f3c3b")
LAMP = rgb("66745a")
NET = [rgb(c) for c in ("4c5d32", "3b4b29", "676f3c", "59573a")]


# --- sandbags ---------------------------------------------------------------------------------------------


def bag(m, at, yaw, length, depth=DEPTH, height=0.255, tone=0.0, half=False, tie=0):
    """A sandbag lying along its own x: a flattened pillow with a seam around and pinched corners.
    half: cut at x = 0 (only the -x part), for the ends of sections; tie: +-1 puts the tied neck at that end."""
    rng = m.rng
    l, d, h = length / 2, depth / 2, height / 2
    j = lambda k: rng.uniform(-k, k)
    # the seam's outline and the flat middle, both counter-clockwise from the corner (-x, -z)
    seam = [(-l, -d * 0.97), (-l * 0.40, -d), (l * 0.40, -d), (l, -d * 0.97), (l * 0.93, 0), (l, d * 0.97), (l * 0.40, d),
            (-l * 0.40, d), (-l, d * 0.97), (-l * 0.93, 0)]
    core = [(-l * 0.70, -d * 0.66), (0, -d * 0.74), (l * 0.70, -d * 0.66), (l * 0.70, d * 0.66), (0, d * 0.74), (-l * 0.70, d * 0.66)]
    skirt = [(9, 0, 10), (0, 1, 10), (1, 11, 10), (1, 2, 11), (2, 12, 11), (2, 3, 12), (3, 4, 12), (4, 13, 12), (4, 5, 13),
             (5, 6, 13), (6, 14, 13), (6, 7, 14), (7, 15, 14), (7, 8, 15), (8, 9, 15), (9, 10, 15)]
    lid = [(10, 11, 14, 15), (11, 12, 13, 14)]
    if half:
        seam = [(-l, -d * 0.97), (-l * 0.40, -d), (0, -d), (0, d), (-l * 0.40, d), (-l, d * 0.97), (-l * 0.93, 0)]
        core = [(-l * 0.70, -d * 0.66), (0, -d * 0.74), (0, d * 0.74), (-l * 0.70, d * 0.66)]
        skirt = [(6, 0, 7), (0, 1, 7), (1, 8, 7), (1, 2, 8), (3, 4, 9), (4, 10, 9), (4, 5, 10), (5, 6, 10), (6, 7, 10)]
        lid = [(7, 8, 9, 10)]
    n = len(seam)
    flat = lambda x: half and abs(x) < 1e-6  # the cut must be the same in every section
    outline = [Vector((x, -0.032 + (0 if flat(x) else j(0.012)), z)) for x, z in seam]  # low, so that the lit top shows
    top = [Vector((x, h if flat(x) else h * (1.0 if abs(x) < 1e-6 else 0.86) + j(0.010), z)) for x, z in core]
    low = [Vector((x, -h * 0.92, z)) for x, z in core]
    turn = Matrix.Rotation(yaw, 3, "Y")
    place = lambda p: Vector(at) + turn @ p
    up, down = [place(p) for p in outline + top], [place(p) for p in outline + low]
    faces = [[up[i] for i in f] for f in skirt + lid] + [[down[i] for i in reversed(f)] for f in skirt + lid]
    base = shade(BAG, tone)
    colors = [base] * len(skirt) + [shade(base, 0.06)] * len(lid) + [shade(base, -0.05)] * len(skirt + lid)
    if half:
        faces.append([down[8], down[9], up[3], up[9], up[8], up[2]])
        colors.append(shade(base, -0.10))
    skin(m, faces, colors, "", 0.02)
    if tie:
        p = Vector((l * tie * 0.96, 0.0, 0))
        fan = [place(p + Vector((tie * 0.075, y, z))) for y, z in ((0.020, -0.050), (-0.028, 0.0), (0.020, 0.050))]
        neck = place(p - Vector((tie * 0.03, 0, 0)))
        skin(m, [[neck, fan[0], fan[1]], [neck, fan[1], fan[2]], [neck, fan[2], fan[0]], fan], shade(BAG, -0.12), "")


def bag_line(m, y, spans, yaw, origin=(0, 0), tone=0.0):
    """Bags one after another; spans: (from, to, cut at: None, -1 or 1) along a line turned by yaw around origin."""
    turn = Matrix.Rotation(yaw, 3, "Y")
    for a, b, cut in spans:
        t = tone if cut else tone + m.rng.uniform(-0.15, 0.09)
        if cut:
            at, length, spin = (a if cut < 0 else b), (b - a) * 2, (math.pi if cut < 0 else 0.0)
        else:
            at, length, spin = (a + b) / 2, b - a, m.rng.uniform(-0.045, 0.045) + (math.pi if m.rng.random() < 0.5 else 0)
        side = 0.0 if cut else m.rng.uniform(-0.018, 0.018)
        p = turn @ Vector((at, 0, side))
        bag(m, (p.x + origin[0], y, p.z + origin[1]), yaw + spin, length + 0.035, half=bool(cut), tone=t)


def core(m, a, b):
    """Dark filling inside the wall, so that nobody sees through the gaps between bags."""
    beam(m, a, b, 0.14, 0.84, shade(BAG, -0.32), jitter=0.0)


def straight_rows(m, shift=0.0):
    for r in range(5):
        y = 0.108 + r * ROW
        x = shift
        if r % 2 == 0:
            spans = [(x - 1 + i * 0.5, x - 0.5 + i * 0.5, None) for i in range(4)]
        else:
            spans = [(x - 1, x - 0.75, -1)] + [(x - 0.75 + i * 0.5, x - 0.25 + i * 0.5, None) for i in range(3)] + [(x + 0.75, x + 1, 1)]
        bag_line(m, y, spans, 0.0, tone=-0.03 * (4 - r) + 0.03)


def shaded_beside(model, neighbours):
    """Bakes shadows as if the neighbouring sections were there, but keeps the cut ends light."""
    alone = grounded(model, occlusion=0.40)
    count = len(alone)
    neighbours(model)
    beside = grounded(model, occlusion=0.40)[:count]
    out = []
    for a, b in zip(alone, beside):
        points = a[0]
        cut = max(max(p[i] for p in points) - min(p[i] for p in points) < 1e-5 for i in (0, 2))
        out.append(a if cut else b)
    return out


def sandbags_straight():
    m = Model({}, 31)
    straight_rows(m)
    core(m, (-0.985, 0.47, 0), (0.985, 0.47, 0))

    def neighbours(model):
        straight_rows(model, -2.0)
        straight_rows(model, 2.0)
    return m, shaded_beside(m, neighbours)


def sandbags_corner():
    m = Model({}, 32)
    q = DEPTH / 2
    for r in range(5):
        y = 0.108 + r * ROW
        tone = -0.03 * (4 - r) + 0.03
        # one arm runs through the corner, the other ends at it; the next row the other way round
        if r % 2 == 0:
            through, ending = [(-q, 0.5, None), (0.5, 1.0, None)], [(q - 0.02, 0.5, None), (0.5, 1.0, None)]
        else:
            ending, through = [(-q, 0.25, None), (0.25, 0.75, None), (0.75, 1.0, 1)], [(q - 0.02, 0.75, None), (0.75, 1.0, 1)]
        bag_line(m, y, through, 0.0, tone=tone)
        bag_line(m, y, ending, -math.pi / 2, tone=tone)
    core(m, (-0.10, 0.47, 0), (0.985, 0.47, 0))
    core(m, (0, 0.47, 0.05), (0, 0.47, 0.985))

    def neighbours(model):
        straight_rows(model, 2.0)
        for r in range(5):
            bag_line(model, 0.108 + r * ROW, [(1.0, 1.5, None)], -math.pi / 2)
    return m, shaded_beside(m, neighbours)


def sandbags_nest():
    """A ring 2.6 m wide with the way in at the back (+z). There is a low spot in front for a machine gun."""
    m = Model({}, 33)
    middle, count = 1.09, 13
    step = math.tau / count
    for r in range(5):
        y = 0.108 + r * ROW
        if r % 2 == 0:
            places = [(i, 0.60) for i in range(-5, 6) if r < 4 or i]  # the top row leaves a low spot for the gun
        else:
            places = [(-5.27, 0.31)] + [(i + 0.5, 0.60) for i in range(-5, 5)] + [(5.27, 0.31)]
        for i, length in places:
            a = i * step  # from the front, -z
            radius = middle - 0.012 * r + m.rng.uniform(-0.012, 0.012)
            end = i in (places[0][0], places[-1][0])
            bag(m, (math.sin(a) * radius, y, -math.cos(a) * radius), -a + m.rng.uniform(-0.05, 0.05), length,
                tone=-0.03 * (4 - r) + 0.03 + m.rng.uniform(-0.15, 0.09), tie=(1 if i > 0 else -1) if end else 0)
    return m, grounded(m, occlusion=0.40)


# --- obstacles --------------------------------------------------------------------------------------------


def barbed_wire():
    m = Model({}, 34)
    axis, radius, turns, steps = 0.52, 0.38, 6, 9
    steel = rgb("70767a")
    m.box((0, axis, 0), (2.0, 0.062, 0.062), TIMBER, "", (0, 0, 0))
    for x in (-0.5, 0.5):
        for s in (-1, 1):
            beam(m, (x + s * 0.034, 0.0, -s * 0.37), (x + s * 0.034, 1.02, s * 0.34), 0.066, 0.075, shade(TIMBER, 0.05 * s))
        m.tube([(x - 0.075, axis, 0), (x + 0.075, axis, 0)], 0.055, shade(ROPE, -0.2), "", 6)
    # the coil: whole turns, so that sections join
    coil = []
    for i in range(turns * steps + 1):
        a = math.tau * i / steps + 0.6
        wob = 1 + 0.07 * math.sin(math.tau * i / (turns * steps) * 3)
        coil.append(Vector((-1 + 2 * i / (turns * steps), axis + math.sin(a) * radius * wob, math.cos(a) * radius * wob)))
    wire(m, coil, 0.012, steel)
    along = [[Vector((-1, axis + 0.27, 0.0)), Vector((0, axis + 0.23, 0.02)), Vector((1, axis + 0.27, 0.0))],
             [Vector((-1, axis - 0.10, -0.30)), Vector((0, axis - 0.13, -0.30)), Vector((1, axis - 0.10, -0.30))]]
    for line in along:
        wire(m, line, 0.010, steel)
    # a barb is two crossed slivers
    spots = [(coil[i], coil[i + 1] - coil[i]) for i in range(1, len(coil) - 1, 3)]
    spots += [(line[k].lerp(line[k + 1], t), Vector((1, 0, 0))) for line in along for k in (0, 1) for t in (0.2, 0.7)]
    for p, d in spots:
        d = d.normalized()
        side = d.cross(Vector((0.3, 1, 0.2))).normalized()
        up = side.cross(d)
        for one, two in ((side, up), (up, side)):
            long, wide = (one + d * 0.45) * 0.056, two * 0.014
            thick = long.cross(wide).normalized() * 0.010
            q = [p + long, p - long, p + wide + thick, p - wide + thick]
            skin(m, [[q[0], q[1], q[2]], [q[0], q[3], q[1]], [q[0], q[2], q[3]], [q[1], q[3], q[2]]], shade(steel, 0.15), "")
    return m, grounded(m)


def hedgehog():
    """Three crossed steel girders, 1.2 m high."""
    m = Model({}, 35)
    upright = Vector((1, 1, 1)).normalized().rotation_difference(Vector((0, 1, 0))).to_matrix()
    upright = Matrix.Rotation(math.radians(20), 3, "Y") @ upright
    half, w, h, t = 0.93, 0.075, 0.085, 0.011  # half the length, half the flange, half the height, the web
    outline = [(-w, -h), (w, -h), (w, -h + 0.022), (t, -h + 0.022), (t, h - 0.022), (w, h - 0.022), (w, h), (-w, h), (-w, h - 0.022),
               (-t, h - 0.022), (-t, -h + 0.022), (-w, -h + 0.022)]
    lift = 0.0
    frames = []
    for k in range(3):
        d, u, v = [Vector([1.0 if i == (k + j) % 3 else 0.0 for i in range(3)]) for j in range(3)]
        frames.append((d, u, v, Vector()))
    lowest = min((upright @ (off + d * e * half + u * a + v * b)).y for d, u, v, off in frames for e in (-1, 1) for a, b in outline)
    lift = -lowest - 0.01
    put = lambda p: upright @ p + Vector((0, lift, 0))
    for k, (d, u, v, off) in enumerate(frames):
        color = shade(RAIL, (0.0, 0.07, -0.08)[k])
        ends = []
        for e in (-1, 1):
            chop = lambda a, b: e * (half - (0.035 if a * e > 0.05 and b > 0 else 0.0))  # a torn corner
            ends.append([put(off + d * chop(a, b) + u * a + v * b) for a, b in outline])
        n = len(outline)
        faces = [[ends[0][i], ends[0][(i + 1) % n], ends[1][(i + 1) % n], ends[1][i]] for i in range(n)]
        colors = [shade(color, 0.10 if i in (0, 6) else -0.12 if i in (3, 9) else 0.0) for i in range(n)]
        for e in (0, 1):  # an I shows three rectangles at its ends
            for quad in ((0, 1, 2, 11), (3, 4, 9, 10), (5, 6, 7, 8)):
                f = [ends[e][i] for i in quad]
                faces.append(f if e else f[::-1])
                colors.append(shade(color, 0.22))
        skin(m, faces, colors, "", 0.04)
        # a gusset plate in the plane of the other two girders, with bolts
        r1, r2 = 0.27, 0.13
        plate = [(-r1, -r2), (-r2, -r1), (r2, -r1), (r1, -r2), (r1, r2), (r2, r1), (-r2, r1), (-r1, r2)]
        m.loft([[put(u * a + v * b + d * s) for a, b in plate] for s in (-0.014, 0.014)], shade(RAIL, 0.10), "")
        for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            c = u * a * 0.145 + v * b * 0.145
            m.tube([put(c - d * 0.028), put(c + d * 0.028)], 0.020, shade(RAIL, 0.30), "", 4)
    return m, grounded(m, dirt=0.25)


def camouflage_net():
    """4.2 x 3.2 m on six posts, about 2.2 m high: a truck's bonnet or a gun hides under it."""
    m = Model({}, 36)
    rng = random.Random(12)
    nx, nz, sx, sz = 12, 9, 2.1, 1.6
    posts = {(-1, -1): 2.10, (0, -1): 2.02, (1, -1): 2.12, (-1, 1): 2.25, (0, 1): 2.35, (1, 1): 2.20}
    noise = [(rng.uniform(-2, 2), rng.uniform(-2, 2), rng.randrange(4), rng.uniform(0.6, 1.1)) for _ in range(34)]

    def height(u, v):
        """u, v in -1..1: hung between the posts."""
        side = lambda s: (lambda a, b, c: a + (b - a) * (u + 1) if u < 0 else b + (c - b) * u)(posts[-1, s], posts[0, s], posts[1, s])
        base = side(-1) + (side(1) - side(-1)) * (v + 1) / 2
        dip = math.sin(math.pi * abs(u)) ** 2 if abs(u) < 1 else 0
        return base - 0.13 * dip - (0.30 - 0.14 * dip) * (1 - v * v)

    grid = []
    for j in range(nz + 1):
        row = []
        for i in range(nx + 1):
            u, v = -1 + 2 * i / nx, -1 + 2 * j / nz
            edge = i in (0, nx) or j in (0, nz)
            k = 0.0 if edge else 0.055
            x, z = u * sx + rng.uniform(-k, k), v * sz + rng.uniform(-k, k)
            pull = 0.10 * math.sin(math.pi * abs(u)) ** 2 if j in (0, nz) else 0.0
            pull_x = 0.12 * (1 - v * v) if i in (0, nx) else 0.0
            row.append(Vector((x - math.copysign(pull_x, u), height(u, v) + rng.uniform(-0.025, 0.025) * (not edge),
                               z - math.copysign(pull, v))))
        grid.append(row)
    # torn openings: groups of cells left out
    holes = set()
    for i, j, shape in ((2, 2, 0), (5, 1, 1), (9, 2, 2), (11, 3, 1), (3, 5, 2), (7, 4, 0), (10, 6, 0), (1, 7, 1), (5, 7, 1), (8, 7, 1),
                        (11, 6, 2), (6, 5, 1)):
        for di, dj, part in (((0, 0, 0), (1, 0, 1), (0, 1, 2)), ((0, 0, 1), (1, 0, 2)), ((0, 0, 2), (1, 0, 0), (1, 1, 1)))[shape]:
            holes.add((i + di, j + dj, 0))
            holes.add((i + di, j + dj, 1))
            holes.discard((i + di, j + dj, part % 2) if part else None)
    faces, colors = [], []

    def add(points):
        c = sum(points, Vector()) / 3
        near = min(noise, key=lambda n: math.dist((c.x, c.z), n[:2]) / n[3])
        faces.append(points)
        colors.append(NET[near[2]])
    for j in range(nz):
        for i in range(nx):
            a, b, c, d = grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]
            pair = ((a, b, c), (a, c, d)) if (i + j) % 2 else ((a, b, d), (b, c, d))
            for k, tri in enumerate(pair):
                if (i, j, k) not in holes:
                    add(list(tri))
    cloth(m, faces, colors, "", (0, -9, 0), 0.016, -0.30, 0.06)
    # cords left across the openings
    for i, j in sorted({h[:2] for h in holes}):
        if i < nx and j < nz and (i, j, 0) in holes and (i, j, 1) in holes:
            for p, q in ((grid[j][i], grid[j + 1][i + 1]), (grid[j][i + 1], grid[j + 1][i])):
                n = (q - p).cross(Vector((0, 1, 0))).normalized() * 0.011
                h = Vector((0, 0.008, 0))
                f = [p + n, p - n, q + h, q - h]
                skin(m, [[f[0], f[1], f[2]], [f[0], f[3], f[1]], [f[0], f[2], f[3]], [f[1], f[3], f[2]]], NET[1], "")
    # the skirt hanging from the edge, uneven
    border = grid[0][::2] + [grid[j][nx] for j in range(2, nz, 2)] + grid[nz][::-2] + [grid[j][0] for j in range(nz - 2, 0, -2)]
    faces, colors = [], []
    drop = [p + Vector((p.x * 0.012, -rng.uniform(0.10, 0.25), p.z * 0.015)) for p in border]
    for i in range(len(border)):
        j = (i + 1) % len(border)
        add([border[i], border[j], drop[j]])
        add([border[i], drop[j], drop[i]])
    cloth(m, faces, colors, "", (0, 1.9, 0), 0.016, -0.30, 0.06)
    # posts, ropes and pegs
    for (u, v), y in posts.items():
        x, z = u * sx * 0.985, v * sz * 0.975
        beam(m, (x, 0, z), (x, y + 0.10, z), 0.085, 0.085, TIMBER)
        top = Vector((x, y - 0.02, z + v * 0.05))
        if u:
            guy(m, top, (x + u * 0.85, 0, z + v * 0.25), 0.010)
            guy(m, top, (x + u * 0.20, 0, z + v * 0.85), 0.010)
        else:
            guy(m, top, (x, 0, z + v * 0.95), 0.010)
    return m, grounded(m)


# --- trench and tower -------------------------------------------------------------------------------------


def trench_wall():
    """1.24 m wide between the walls; the wall towards the enemy (-z) has the ladder."""
    floor, top, inner = -1.4, 0.25, 0.62
    m = Model({"wall": (None, (0, 0, 0)), "ladder": ("wall", (0, floor, -0.40))}, 37)
    w = "wall"
    boards = [(-1.42, -1.10), (-1.085, -0.76), (-0.745, -0.43), (-0.415, -0.09), (-0.075, 0.25)]
    for s in (-1, 1):
        for r, (lo, hi) in enumerate(boards):
            tone = shade(PLANK, ((-0.04, 0.05, -0.08, 0.06, 0.0), (0.05, -0.06, 0.03, -0.03, 0.08))[s > 0][r])
            z = s * (inner + 0.024 + (0.010 if r % 2 else 0.0))
            joint = (None, 0.18, None, -0.30, None)[r] if s < 0 else (0.0, None, -0.12, None, 0.26)[r]
            for a, b in ([(-1, 1)] if joint is None else [(-1, joint - 0.006), (joint + 0.006, 1)]):
                m.box(((a + b) / 2, (lo + hi) / 2, z), (b - a, hi - lo, 0.044), shade(tone, 0.05 if a > -1 else 0.0), w)
        for x in (-0.5, 0.5):
            beam(m, (x, floor - 0.02, s * (inner - 0.045)), (x, top + 0.07, s * (inner - 0.030)), 0.105, 0.085, shade(PLANK, -0.10), w)
            for y in (-1.22, -0.58, 0.10):
                m.box((x, y, s * (inner - 0.082)), (0.026, 0.026, 0.012), IRON, w)
    # duckboards: two runners and slats at an even pitch
    for z in (-0.34, 0.34):
        m.box((0, floor - 0.045, z), (2.0, 0.05, 0.07), shade(PLANK, -0.30), w)
    for i in range(8):
        m.box((-0.875 + i * 0.25, floor - 0.012, m.rng.uniform(-0.012, 0.012)), (0.185, 0.030, 1.03), shade(PLANK, (0.10, -0.02, 0.05, -0.08)[i % 4]), w,
              (0, 0 if i in (0, 7) else m.rng.uniform(-1.5, 1.5), 0))
    # the ladder leans on the front wall
    foot, head = Vector((0, floor, -0.22)), Vector((0, top + 0.22, -0.56))
    for x in (-0.19, 0.19):
        beam(m, foot + Vector((x, 0, 0)), head + Vector((x * 0.92, 0, 0)), 0.050, 0.062, shade(PLANK, 0.10), "ladder")
    for i in range(5):
        p = foot.lerp(head, 0.14 + i * 0.165)
        m.box(p + Vector((0, 0, 0.034)), (0.46, 0.055, 0.030), shade(PLANK, 0.18), "ladder", (-11, 0, m.rng.uniform(-1.5, 1.5)))
    out = []
    for points, colors, weights in low_poly_faces(m):
        ks = [0.66 + 0.34 * min(1.0, max(0.0, (p.y - floor + 0.05) / 1.1)) for p in points]  # darker towards the bottom
        out.append((points, [tuple(c * k for c in color) for color, k in zip(colors, ks)], weights))
    return m, out


def watchtower():
    """The floor is 3.0 m up, 2 x 2 m; the ladder and the way in are at the back (+z)."""
    m = Model({}, 38)
    deck, foot, half, eave = 3.0, 1.18, 0.92, 4.95
    dark, light = shade(PLANK, -0.12), shade(PLANK, 0.06)
    leg = lambda y: foot + (half - foot) * y / deck
    corners = [(-1, -1), (1, -1), (1, 1), (-1, 1)]
    for x, z in corners:
        beam(m, (x * foot, 0, z * foot), (x * half, deck - 0.1, z * half), 0.15, 0.15, dark)
        beam(m, (x * half, deck - 0.1, z * half), (x * half, eave, z * half), 0.11, 0.11, dark)
    for k in range(4):
        (ax, az), (bx, bz) = corners[k], corners[(k + 1) % 4]
        out = Vector(((ax + bx) / 2, 0, (az + bz) / 2))
        at = lambda x, z, y, o: Vector((x * leg(y), y, z * leg(y))) + out * o
        along = Vector((bx - ax, 0, bz - az)) / 2
        beam(m, at(ax, az, 0.55, 0.09) - along * 0.12, at(bx, bz, 0.55, 0.09) + along * 0.12, 0.055, 0.14, light)
        beam(m, at(ax, az, 0.62, 0.05), at(bx, bz, 2.72, 0.05), 0.045, 0.10, PLANK)
        beam(m, at(bx, bz, 0.62, 0.095), at(ax, az, 2.72, 0.095), 0.045, 0.10, shade(PLANK, 0.03))
        beam(m, Vector((ax * half, deck - 0.11, az * half)) + out * 0.08 - along * 0.16, Vector((bx * half, deck - 0.11, bz * half)) + out * 0.08 + along * 0.16,
             0.06, 0.15, light)
        for x, z, y in ((ax, az, 0.55), (bx, bz, 0.55)):
            p = at(x, z, y, 0.115)
            m.tube([p, p + out * 0.018], 0.026, STEEL, "", 5)
    for i in range(9):
        m.box((-0.96 + i * 0.24, deck - 0.012, m.rng.uniform(-0.02, 0.02)), (0.226, 0.045, 2.18), shade(PLANK, (0.12, 0.0, 0.08, -0.06, 0.05)[i % 5]), "")
    # the parapet of upright boards; at the back it leaves room for the ladder
    for k in range(4):
        (ax, az), (bx, bz) = corners[k], corners[(k + 1) % 4]
        out = Vector(((ax + bx) / 2, 0, (az + bz) / 2))
        along = Vector((bx - ax, 0, bz - az)) / 2
        gaps = [(-1.06, 1.06)] if k != 2 else [(-1.06, -0.34), (0.34, 1.06)]
        for a, b in gaps:
            count = max(3, round((b - a) / 0.235))
            for i in range(count):
                w = (b - a) / count
                c = along * (a + w * (i + 0.5)) + out * (half + 0.075)
                h = 0.86 + m.rng.uniform(-0.015, 0.02)
                size = (w - 0.014, h, 0.034) if abs(along.x) > 0.5 else (0.034, h, w - 0.014)
                m.box((c.x, deck + 0.02 + h / 2, c.z), size, shade(PLANK, m.rng.uniform(-0.10, 0.12)), "")
            beam(m, along * (a - 0.02) + out * (half + 0.075) + Vector((0, deck + 0.92, 0)),
                 along * (b + 0.02) + out * (half + 0.075) + Vector((0, deck + 0.92, 0)), 0.115, 0.065, light)
        if k != 2:
            beam(m, along * -0.92 + out * (half + 0.035) + Vector((0, deck + 0.42, 0)), along * 0.92 + out * (half + 0.035) + Vector((0, deck + 0.42, 0)),
                 0.045, 0.08, dark)
        # the eaves' beams and knee braces
        beam(m, along * -1.12 + out * half + Vector((0, eave, 0)), along * 1.12 + out * half + Vector((0, eave, 0)), 0.09, 0.11, PLANK)
    # the roof: the ridge runs along z, boards run down the slopes
    rise, reach, ridge = 0.62, 1.34, eave + 0.72
    for z in (-half, half):
        beam(m, (0, eave, z), (0, ridge - 0.05, z), 0.08, 0.08, dark)
        for s in (-1, 1):
            beam(m, (0, ridge - 0.07, z), (s * (reach - 0.06), eave + 0.04, z), 0.06, 0.09, dark)
    beam(m, (0, ridge - 0.06, -1.30), (0, ridge - 0.06, 1.30), 0.07, 0.10, dark)
    for s in (-1, 1):
        for i in range(9):
            z = -1.24 + i * 0.31
            low = reach + m.rng.uniform(-0.03, 0.05)
            lay = 0.032 * (i % 2)
            slope = (ridge - eave - 0.05) / reach
            a, b = Vector((s * 0.01, ridge + lay, z)), Vector((s * low, ridge - slope * low + lay, z))
            m.loft([[p + Vector((0, y, w)) for y, w in ((-0.018, -0.168), (0.018, -0.168), (0.018, 0.168), (-0.018, 0.168))] for p in (a, b)],
                   shade(PLANK, m.rng.uniform(-0.12, 0.16)), "")
        m.box((s * 0.075, ridge + 0.040, 0), (0.19, 0.028, 2.84), shade(PLANK, -0.05), "", (0, 0, -s * 27))
    # the ladder
    low, high = Vector((0, 0, foot + 0.62)), Vector((0, deck + 0.62, half + 0.16))
    for x in (-0.23, 0.23):
        beam(m, low + Vector((x, 0, 0)), high + Vector((x, 0, 0)), 0.055, 0.075, shade(PLANK, 0.12))
    for i in range(10):
        p = low.lerp(high, 0.075 + i * 0.086)
        m.box(p, (0.56, 0.050, 0.036), shade(PLANK, 0.20), "", (0, 0, m.rng.uniform(-1.5, 1.5)))
    return m, grounded(m)


# --- searchlight ------------------------------------------------------------------------------------------


def searchlight():
    m = Model({"base": (None, (0, 0, 0)), "yoke": ("base", (0, 0.98, 0)), "lamp": ("yoke", (0, 1.58, 0))}, 39)
    b, y, l = "base", "yoke", "lamp"
    dark = shade(LAMP, -0.20)
    # the tripod
    for k in range(3):
        a = math.tau * k / 3 + math.pi / 3
        d = Vector((math.sin(a), 0, math.cos(a)))
        beam(m, d * 0.10 + Vector((0, 0.86, 0)), d * 0.50 + Vector((0, 0.05, 0)), 0.065, 0.075, LAMP, b)
        beam(m, d * 0.05 + Vector((0, 0.27, 0)), d * 0.385 + Vector((0, 0.22, 0)), 0.045, 0.045, dark, b)
        m.box(d * 0.52 + Vector((0, 0.025, 0)), (0.15, 0.05, 0.15), dark, b, (0, math.degrees(a), 0), (0.8, 0.8))
    lathe(m, (0, 0, 0), "y", [(0.050, 0.20), (0.050, 0.80), (0.15, 0.86), (0.15, 0.92), (0.11, 0.94), (0.11, 0.98)],
          [dark, LAMP, LAMP, shade(LAMP, 0.1), dark], b, 8)
    # the yoke
    lathe(m, (0, 0.98, 0), "y", [(0.14, 0), (0.14, 0.05), (0.07, 0.08), (0.07, 0.14)], [LAMP, LAMP, dark], y, 8)
    fork = [(-0.455, 1.66), (-0.455, 1.36), (-0.24, 1.12), (0.24, 1.12), (0.455, 1.36), (0.455, 1.66)]
    rings = []
    for i, (x, h) in enumerate(fork):
        nx, nh = [(1, 0), (0.92, 0.38), (0.38, 0.92), (-0.38, 0.92), (-0.92, 0.38), (-1, 0)][i]
        rings.append([(x + nx * t, h + nh * t, z) for t, z in ((-0.022, -0.055), (0.022, -0.055), (0.022, 0.055), (-0.022, 0.055))])
    m.loft(rings, LAMP, y)
    for s in (-1, 1):
        lathe(m, (s * 0.455, 1.58, 0), "x", [(0.055, -0.045), (0.055, 0.045)], STEEL, y, 7)
    # the lamp: a drum open at the front, glass set back in the rim
    c = Vector((0, 1.58, 0))
    glass = rgb("f4e6ae")
    lathe(m, c, "z", [(0.17, 0.40), (0.31, 0.33), (0.375, 0.20), (0.375, -0.08), (0.395, -0.085), (0.395, -0.125), (0.375, -0.13), (0.375, -0.25), (0.410, -0.26),
                      (0.410, -0.32), (0.360, -0.32), (0.350, -0.275)],
          [LAMP, shade(LAMP, 0.05), LAMP, dark, dark, dark, LAMP, dark, shade(LAMP, 0.08), shade(LAMP, 0.15), dark], l, 12, (dark, False))
    dome = [[c + Vector((math.cos(math.tau * (i + 0.5) / 12) * r, math.sin(math.tau * (i + 0.5) / 12) * r, z)) for i in range(12)]
            for r, z in ((0.350, -0.280), (0.17, -0.305))]
    tip = c + Vector((0, 0, -0.312))
    look = [glass, rgb("c9dfe0")]
    faces = [[dome[0][i], dome[0][(i + 1) % 12], dome[1][(i + 1) % 12], dome[1][i]] for i in range(12)]
    faces += [[dome[1][i], dome[1][(i + 1) % 12], tip] for i in range(12)]
    skin(m, faces + [dome[0][::-1]], [look[1] if i % 4 else shade(look[1], 0.35) for i in range(12)] + [glass] * 12 + [dark], l, 0.04)
    for k in range(4):
        a = math.tau * k / 8
        d = Vector((math.cos(a), math.sin(a), 0)) * 0.365
        beam(m, c + d + Vector((0, 0, -0.318)), c - d + Vector((0, 0, -0.318)), 0.012, 0.014, dark, l, False)
    lathe(m, c + Vector((0, 0, -0.33)), "z", [(0.050, 0), (0.035, -0.022)], LAMP, l, 7, (False, True))
    # the vent on top with slots, ribs on the sides, a handle at the back
    m.box(c + Vector((0, 0.395, 0.05)), (0.25, 0.10, 0.26), shade(LAMP, 0.05), l, taper=(0.9, 0.9))
    m.box(c + Vector((0, 0.450, 0.05)), (0.29, 0.022, 0.30), LAMP, l)
    for i in range(4):
        m.box(c + Vector((-0.075 + i * 0.05, 0.400, -0.076)), (0.022, 0.050, 0.012), shade(LAMP, -0.65), l, (-5, 0, 0))
    for s in (-1, 1):
        for i in range(3):
            a = math.radians(90 - s * (32 + i * 13))
            p = c + Vector((math.cos(a) * 0.372, math.sin(a) * 0.372, 0.06))
            m.box(p, (0.018, 0.030, 0.20), dark, l, (0, 0, math.degrees(a)))
    m.tube([c + Vector(p) for p in ((-0.12, 0, 0.385), (-0.12, 0, 0.47), (0.12, 0, 0.47), (0.12, 0, 0.385))], 0.014, STEEL, l, 4)
    # the generator in its frame and the cable
    g = Vector((0.98, 0, 0.42))
    for z in (-0.17, 0.17):
        m.tube([g + Vector(p) for p in ((-0.27, 0.02, z), (-0.27, 0.40, z), (-0.23, 0.45, z), (0.23, 0.45, z), (0.27, 0.40, z), (0.27, 0.02, z))],
               0.016, dark, b, 4)
    for x in (-0.27, 0.27):
        for h in (0.03, 0.30):
            beam(m, g + Vector((x, h, -0.17)), g + Vector((x, h, 0.17)), 0.026, 0.026, dark, b)
    beam(m, g + Vector((-0.27, 0.07, 0)), g + Vector((0.27, 0.07, 0)), 0.24, 0.03, dark, b)
    lathe(m, g + Vector((-0.10, 0.20, 0)), "x", [(0.08, -0.12), (0.125, -0.10), (0.125, 0.09), (0.105, 0.10)], [GUNMETAL, LAMP, dark], b, 8)
    m.box(g + Vector((0.12, 0.205, 0)), (0.18, 0.24, 0.22), shade(LAMP, -0.05), b)
    m.box(g + Vector((0.02, 0.375, 0)), (0.36, 0.09, 0.22), LAMP, b, taper=(0.92, 0.88))
    lathe(m, g + Vector((-0.08, 0.42, 0)), "y", [(0.030, 0), (0.030, 0.022)], STEEL, b, 6, (False, True))
    lathe(m, g + Vector((0.12, 0.21, -0.112)), "z", [(0.065, 0), (0.055, -0.03)], GUNMETAL, b, 8, (False, STEEL))
    wire(m, [g + Vector((-0.20, 0.16, -0.08)), g + Vector((-0.38, 0.03, -0.16)), g + Vector((-0.52, 0.016, -0.02)), g + Vector((-0.72, 0.016, -0.12)),
             (0.16, 0.05, 0.20), (0.075, 0.42, 0.09), (0.09, 0.86, 0.12)], 0.019, GUNMETAL, b, 3)
    return m, grounded(m)


def main():
    for build in (sandbags_straight, sandbags_corner, sandbags_nest, barbed_wire, hedgehog, trench_wall, watchtower, camouflage_net,
                  searchlight):
        model, faces = build()
        name = build.__name__
        write_glb(os.path.join(OUT, name + ".glb"), name, faces, model.bones or None)


if __name__ == "__main__":
    main()
