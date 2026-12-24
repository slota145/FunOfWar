"""Builds the village vehicles after docs/references/street_props.jpg: the horse cart, the bicycle and the family car.

    blender -b --python-exit-code 1 -P tools/blender/street_vehicles.py

They stand on y = 0 and face -z. Wheels are bones with the origin in the axle; roll them around x.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, rgb, rotation, shade  # noqa: E402
from street_props import (BOARD, BOARD_DARK, IRON, dirt, drop, hoop, lathe, nail, plate, save, split)  # noqa: E402

PAINT = rgb("3f4d63")
CHROME = rgb("b9bdbd")
RUBBER = rgb("3b3936")
GLASS = rgb("c3ccc9")
GLASS_DARK = rgb("8f9a99")
BIKE = rgb("2f5a41")
SACKING = rgb("c9b27f")
ACROSS = (0, 0, -90)  # turns a lathe or a hoop around the x axis, its heights then go along x


def hide_bands(m, sides, *hidden):
    """Leaves out bands (counted from the start of the profile) of the last hoop or lathe that lie inside another part."""
    part = m.parts[-1]
    keep = [i for i in range(len(part.faces)) if i // sides not in hidden]
    part.faces, part.colors = [part.faces[i] for i in keep], [part.colors[i] for i in keep]


def open_ends(m):
    """Leaves out both ends of the last tube."""
    part = m.parts[-1]
    part.faces, part.colors = part.faces[:-2], part.colors[:-2]


def strip(m, points, out, width, thick, color, **kw):
    """A moulding on the body of the car: a ribbon without its ends and its hidden side."""
    m.ribbon(points, out, width, thick, color, "body", **kw)
    open_ends(m)
    part = m.parts[-1]
    keep = [i for i in range(len(part.faces)) if i % 4]
    part.faces, part.colors = [part.faces[i] for i in keep], [part.colors[i] for i in keep]


# --- the cart ---------------------------------------------------------------------------------------------


def horse_cart():
    """A two-wheeler resting on its shafts. The horse goes between them, at x = 0, z = -2."""
    axle = 0.56
    m = Model({"body": (None, (0, 0, 0)), "wheel_l_0": ("body", (-0.76, axle, 0.10)), "wheel_r_0": ("body", (0.76, axle, 0.10))}, 31)
    rng = m.rng
    for side, x in (("l", -0.76), ("r", 0.76)):
        bone, at, out = "wheel_%s_0" % side, (x, axle, 0.10), 1 if x > 0 else -1
        hoop(m, at, [(0.535, -0.036), (0.560, -0.036), (0.560, 0.036), (0.535, 0.036)], shade(IRON, 0.02), bone, 16, ACROSS)
        hide_bands(m, 16, 3)
        hoop(m, at, [(0.445, -0.035), (0.536, -0.035), (0.536, 0.035), (0.445, 0.035)], BOARD, bone, 16, ACROSS)
        hide_bands(m, 16, 1)
        for i in range(9):
            a = math.tau * i / 9
            m.tube([(x, axle + math.sin(a) * r, 0.10 + math.cos(a) * r) for r in (0.05, 0.455)], [0.030, 0.021], shade(BOARD, 0.06), bone, 4)
            open_ends(m)
        lathe(m, at, [(0.060, -0.085), (0.088, -0.050), (0.088, 0.050), (0.060, 0.085)], shade(BOARD, -0.12), bone, 8, ACROSS)
        for h in (0.062 * out,):
            hoop(m, at, [(0.060, h), (0.086, h - 0.014), (0.086, h + 0.014)], IRON, bone, 8, ACROSS)
            hide_bands(m, 8, 0 if h > 0 else 2)
        lathe(m, at, [(0.034, 0.08 * out), (0.034, 0.115 * out)], IRON, bone, 6, ACROSS)
    m.tube([(-0.70, axle, 0.10), (0.70, axle, 0.10)], 0.038, shade(BOARD_DARK, -0.1), "body", 6)
    # frame and floor
    floor = 0.70
    for x in (-0.36, 0.36):
        m.box((x, 0.630, 0.10), (0.085, 0.075, 1.72), shade(BOARD, -0.18), "body")
    m.box((0, 0.600, 0.10), (0.90, 0.075, 0.13), shade(BOARD, -0.22), "body")
    for i in range(5):
        m.box((-0.48 + i * 0.24, 0.685, 0.10), (0.2400, 0.035, 1.86), shade(BOARD, rng.uniform(-0.10, 0.10)), "body")
        drop(m, (1, 0, 0))
        drop(m, (-1, 0, 0))
    # the sides lean out a little: three boards and stakes on the outside
    long, half = 0.90, 0.575
    for x in (-1, 1):
        for i in range(3):
            y = floor + 0.085 + i * 0.158
            m.box((x * (half + 0.10 * (y - floor)), y, 0.10), (0.028, 0.140, 2 * long - 0.02), shade(BOARD, rng.uniform(-0.12, 0.10)), "body",
                  (rng.uniform(-0.5, 0.5), 0, -5.5 * x))
        for z in (-0.70, -0.17, 0.36, 0.90):
            top = floor + rng.uniform(0.54, 0.60)
            m.tube([(x * (half + 0.022), floor - 0.06, z), (x * (half + 0.022 + 0.10 * (top - floor)), top, z)], 0.034, shade(BOARD, -0.10), "body", 4)
    for z, tilt in ((0.10 - long, 5), (0.10 + long, -5)):
        way = -1 if z < 0 else 1
        for i in range(3):
            y = floor + 0.085 + i * 0.158
            m.box((0, y, z + way * 0.09 * (y - floor)), (2 * half + 0.16 * (y - floor), 0.140, 0.028), shade(BOARD, rng.uniform(-0.10, 0.08)), "body",
                  (-tilt, 0, 0))
        for x in (-0.36, 0.36):
            m.box((x, floor + 0.25, z + way * 0.048), (0.06, 0.52, 0.04), shade(BOARD, -0.12), "body", (-tilt, 0, 0))
    # shafts, resting on the ground
    for x in (-1, 1):
        m.tube([(0.47 * x, 0.640, -0.10), (0.46 * x, 0.640, -0.86), (0.40 * x, 0.36, -1.80), (0.37 * x, 0.050, -2.72)],
               [0.052, 0.052, 0.045, 0.034], shade(BOARD, -0.04), "body", 5)
        m.tube([(0.445 * x, 0.545, -1.17), (0.435 * x, 0.500, -1.32)], 0.057, IRON, "body", 6)
    m.box((0, 0.548, -1.03), (0.88, 0.055, 0.07), shade(BOARD, -0.15), "body", (17, 0, 0))
    # two sacks of flour and a little straw
    for at, turn, size in (((-0.20, floor + 0.13, 0.36), (0, 14, 0), 0.98), ((-0.02, floor + 0.13, -0.42), (0, -76, 0), 0.86)):
        r = rotation(turn)
        rings = []
        for z, a, b in ((-0.42, 0.10, 0.05), (-0.36, 0.20, 0.12), (-0.16, 0.255, 0.175), (0.10, 0.26, 0.185), (0.32, 0.20, 0.13), (0.38, 0.10, 0.05)):
            rings.append([Vector(at) + r @ Vector((math.cos(t) * a, math.sin(t) * b * (1 if math.sin(t) > 0 else 0.7), z)) * size
                          for t in (math.tau * (i + 0.5) / 8 for i in range(8))])
        m.loft(rings, SACKING, "body", jitter=0.07)
        drop(m, (0, -1, 0), 0.6)
        split(m)
        m.tube([Vector(at) + r @ Vector((0, 0.02, -0.40)) * size, Vector(at) + r @ Vector((0, 0.05, -0.52)) * size], [0.045, 0.10],
               shade(SACKING, 0.12), "body", 6)
    return m, dirt(0.5, 0.80), m.bones


# --- the bicycle ------------------------------------------------------------------------------------------


def bicycle():
    """wheel_0 is the front one. It leans on its stand; to lean it on a wall, turn it around z."""
    radius, front, rear = 0.345, -0.56, 0.54
    m = Model({"body": (None, (0, 0, 0)), "wheel_0": ("body", (0, radius, front)), "wheel_1": ("body", (0, radius, rear))}, 7)
    for bone, z in (("wheel_0", front), ("wheel_1", rear)):
        at = (0, radius, z)
        hoop(m, at, [(radius - 0.026, 0.017), (radius, 0), (radius - 0.026, -0.017)], RUBBER, bone, 16, ACROSS)
        hide_bands(m, 16, 2)
        hoop(m, at, [(radius - 0.044, 0), (radius - 0.024, 0.013), (radius - 0.024, -0.013)], CHROME, bone, 16, ACROSS)
        hide_bands(m, 16, 1)
        for i in range(10):
            a = math.tau * (i + 0.5) / 10
            m.tube([(0.016 * (1 if i % 2 else -1), radius, z), (0, radius + math.sin(a) * 0.31, z + math.cos(a) * 0.31)], 0.0035, CHROME, bone, 3)
            open_ends(m)
        lathe(m, at, [(0.020, -0.045), (0.020, 0.045)], shade(CHROME, -0.2), bone, 6, ACROSS)

    def pipe(points, r, color=BIKE, sides=5):
        m.tube(points, r, color, "body", sides)
    crank, seat, neck_low, neck_high = (0, 0.29, 0.085), (0, 0.72, 0.245), (0, 0.66, -0.345), (0, 0.80, -0.305)
    pipe([crank, seat], 0.017)
    pipe([neck_low, (0, 0.47, -0.17), (0, 0.375, -0.005), crank], 0.019)  # the low, bent frame of a town bicycle
    pipe([(0, 0.725, -0.325), (0, 0.575, -0.15), (0, 0.475, 0.02), (0, 0.44, 0.135)], 0.014)
    pipe([(0, 0.62, -0.357), (0, 0.81, -0.300)], 0.024)
    for x in (-1, 1):
        pipe([(0.030 * x, radius, rear), (0.012 * x, 0.69, 0.235)], 0.010, sides=4)
        pipe([(0.030 * x, radius, rear), (0.020 * x, 0.29, 0.10)], 0.011, sides=4)
        pipe([(0.012 * x, 0.635, -0.352), (0.032 * x, 0.52, -0.420), (0.032 * x, radius, front)], [0.014, 0.012, 0.009], sides=4)
        # handlebar: up, out and back to the rider
        pipe([(0, 0.915, -0.275), (0.10 * x, 0.950, -0.315), (0.20 * x, 0.965, -0.255), (0.245 * x, 0.945, -0.130)], 0.011, CHROME)
        pipe([(0.243 * x, 0.946, -0.145), (0.252 * x, 0.935, -0.045)], 0.018, rgb("6a4029"), 6)
        # pedals
        s = -0.155 * x
        end = (0.055 * x, crank[1] + s * 0.95, crank[2] - s * 0.25)
        pipe([(0.045 * x, crank[1], crank[2]), end], 0.010, CHROME, 4)
        m.box((0.105 * x, end[1], end[2]), (0.085, 0.022, 0.065), RUBBER, "body")
    pipe([(0, 0.79, -0.305), (0, 0.925, -0.273)], 0.013, CHROME)
    lathe(m, crank, [(0.014, -0.05), (0.014, 0.05)], CHROME, "body", 6, ACROSS)
    # chain guard on the right
    guard = [(crank[2] - 0.075, crank[1] - 0.02), (crank[2] - 0.045, crank[1] - 0.070), (crank[2] + 0.03, crank[1] - 0.070), (rear - 0.02, radius - 0.035),
             (rear + 0.02, radius), (rear - 0.02, radius + 0.035), (crank[2] + 0.02, crank[1] + 0.085), (crank[2] - 0.05, crank[1] + 0.060)]
    plate(m, guard, 0.016, lambda a, b, d: (0.044 + d, b, a), shade(BIKE, 0.06), "body")
    # mudguards and the stand
    for z, a0, a1 in ((front, 38, 158), (rear, 8, 150)):
        rings = []
        for i in range(7):
            a = math.radians(a0 + (a1 - a0) * i / 6)
            at = lambda r, x: (x, radius + math.sin(a) * r, z + math.cos(a) * r)
            rings.append([at(radius + 0.012, -0.030), at(radius + 0.030, 0), at(radius + 0.012, 0.030), at(radius + 0.020, 0)])
        m.loft(rings, shade(BIKE, -0.05), "body")
    pipe([(-0.03, 0.27, 0.13), (-0.13, 0.005, 0.20)], 0.009, shade(CHROME, -0.25), 4)
    # saddle on springs
    pipe([seat, (0, 0.855, 0.292)], 0.012, CHROME)
    leather = rgb("6b4330")
    m.loft([[(-w, y, z), (w, y, z), (w * 0.8, y + 0.045, z), (-w * 0.8, y + 0.045, z)] for z, w, y in
            ((0.130, 0.018, 0.842), (0.215, 0.034, 0.838), (0.300, 0.088, 0.835), (0.385, 0.098, 0.845), (0.415, 0.060, 0.852))], leather, "body")
    # luggage rack
    for x in (-0.062, 0, 0.062):
        pipe([(x, 0.735, 0.31), (x, 0.735, 0.80)], 0.008, sides=3)
    for z in (0.34, 0.48, 0.62, 0.78):
        pipe([(-0.066, 0.735, z), (0.066, 0.735, z)], 0.007, sides=3)
    for x in (-0.062, 0.062):
        pipe([(x, 0.735, 0.66), (x * 0.55, radius + 0.01, rear + 0.01)], 0.007, sides=3)
    m.box((0, 0.585, 0.838), (0.045, 0.050, 0.022), rgb("c2473a"), "body")
    # a wicker basket with a loaf
    basket = rgb("b98850")
    ring = lambda y, a, b, z: [(x * a, y, z + s * b) for x, s in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    rings = [ring(0.70, 0.115, 0.080, -0.500), ring(0.79, 0.135, 0.095, -0.505), ring(0.88, 0.152, 0.108, -0.510)]
    m.loft(rings, [shade(basket, -0.10), basket], "body")
    m.loft([ring(0.872, 0.162, 0.118, -0.510), ring(0.898, 0.162, 0.118, -0.510)], shade(basket, 0.14), "body")
    m.loft([ring(0.897, 0.140, 0.096, -0.510), ring(0.900, 0.140, 0.096, -0.510)], shade(basket, -0.45), "body")
    pipe([(-0.095, 0.892, -0.50), (-0.045, 0.908, -0.51), (0.055, 0.912, -0.515), (0.105, 0.900, -0.52)], [0.018, 0.034, 0.034, 0.018], rgb("d39a4c"), 6)
    return m, None, m.bones, 0.35


# --- the car ----------------------------------------------------------------------------------------------

FRONT_AXLE, REAR_AXLE, WHEEL_R, TRACK = -1.17, 1.13, 0.325, 0.625


def civilian_car():
    """An invented family saloon, 3.7 m long. Wheels: wheel_l_0, wheel_r_0 in front, _1 at the back."""
    bones = {"body": (None, (0, 0, 0))}
    for i, z in enumerate((FRONT_AXLE, REAR_AXLE)):
        for side, x in (("l", -TRACK), ("r", TRACK)):
            bones["wheel_%s_%d" % (side, i)] = ("body", (x, WHEEL_R, z))
    m = Model(bones, 2)
    _car_wheels(m)
    _car_hull(m)
    _car_cabin(m)
    for x in (-1, 1):
        _car_fenders(m, x)
    _car_face(m)
    _car_trim(m)
    return m, lambda p: 0.80 + 0.20 * min(1.0, max(0.0, (p.y - 0.15) / 0.45)), bones, 0.24


def _car_wheels(m):
    for bone, (_, at) in m.bones.items():
        if bone == "body":
            continue
        out = 1 if at[0] > 0 else -1
        hoop(m, at, [(r, h * out) for r, h in ((0.216, 0.0600), (0.300, 0.075), (0.325, 0.045), (0.325, -0.055), (0.216, -0.055))],
             [shade(RUBBER, 0.05), RUBBER, shade(RUBBER, -0.1), RUBBER, RUBBER], bone, 14, ACROSS, jitter=0.03)
        hide_bands(m, 14, 4)
        disc = [(0.216, -0.050), (0.2165, 0.0605), (0.180, 0.034), (0.092, 0.052), (0.082, 0.070), (0.045, 0.086)]
        colors = [IRON, shade(CHROME, -0.05), rgb("a7a698"), CHROME, shade(CHROME, 0.25)]
        lathe(m, at, [(r, h * out) for r, h in disc], colors, bone, 14, ACROSS, jitter=0.03)
        hide_bands(m, 14, 0)
        for i in range(5):
            a = math.tau * i / 5
            nail(m, (at[0] + 0.040 * out, at[1] + math.sin(a) * 0.140, at[2] + math.cos(a) * 0.140), (out, 0, 0), 0.020, shade(IRON, -0.1), bone)


def _car_hull(m):
    """From the radiator to the tail. Each station: z, half width below, its y, middle, y, shoulder, y, top, y, ridge y."""
    stations = ((-1.50, 0.175, 0.36, 0.205, 0.52, 0.205, 0.800, 0.115, 0.885, 0.900),
                (-1.05, 0.320, 0.32, 0.350, 0.52, 0.330, 0.835, 0.190, 0.930, 0.955),
                (-0.52, 0.570, 0.27, 0.620, 0.50, 0.600, 0.880, 0.380, 0.965, 0.995),
                (0.20, 0.620, 0.25, 0.672, 0.50, 0.655, 0.900, 0.540, 0.950, 0.955),
                (0.95, 0.610, 0.25, 0.660, 0.50, 0.630, 0.895, 0.500, 0.945, 0.950),
                (1.45, 0.530, 0.29, 0.570, 0.50, 0.520, 0.800, 0.380, 0.880, 0.900),
                (1.78, 0.420, 0.36, 0.450, 0.48, 0.410, 0.640, 0.280, 0.715, 0.730))
    rings = []
    for z, b, yb, w, yw, s, ys, t, yt, yr in stations:
        rings.append([(-b, yb, z), (b, yb, z), (w, yw, z), (s, ys, z), (t, yt, z), (0, yr, z), (-t, yt, z), (-s, ys, z), (-w, yw, z)])
    m.loft(rings, PAINT, "body", jitter=0.022)
    split(m)
    m.box((0, 0.30, 0.0), (0.86, 0.16, 3.0), rgb("2c2b2b"), "body")


CABIN = {  # half outlines around the car, (x, z), from the middle of the windscreen to the middle of the back
    "belt": (0.925, ((0.0, -0.535), (0.500, -0.535), (0.612, -0.440), (0.648, 0.200), (0.610, 0.930), (0.420, 1.400), (0.0, 1.480))),
    "sill": (0.975, ((0.0, -0.497), (0.490, -0.497), (0.604, -0.405), (0.640, 0.200), (0.600, 0.915), (0.408, 1.375), (0.0, 1.375))),
    "head": (1.290, ((0.0, -0.262), (0.420, -0.262), (0.520, -0.185), (0.552, 0.200), (0.512, 0.780), (0.345, 1.085), (0.0, 1.085))),
    "roof": (1.385, ((0.0, -0.175), (0.345, -0.155), (0.435, -0.095), (0.462, 0.210), (0.425, 0.690), (0.285, 0.880), (0.0, 0.925))),
    "crown": (1.440, ((0.0, 0.010), (0.190, 0.020), (0.250, 0.060), (0.265, 0.230), (0.245, 0.490), (0.165, 0.590), (0.0, 0.610))),
}


def _car_cabin(m):
    full = lambda half: [(x, z) for x, z in half] + [(-x, z) for x, z in half[-2:0:-1]]
    rings = [[Vector((x, y, z)) for x, z in full(half)] for y, half in CABIN.values()]
    m.loft(rings, PAINT, "body", jitter=0.022)
    drop(m, (0, -1, 0))
    split(m)
    sill, head = rings[1], rings[2]
    count = len(sill)

    def window(i, j, u0, u1, v0, v1, color, cut=0.0):
        """A pane on the wall between the outline points i and j, with a chrome frame. cut: slanted lower corner."""
        a, b, c, d = sill[i % count], sill[j % count], head[j % count], head[i % count]
        at = lambda u, v: a.lerp(b, u).lerp(d.lerp(c, u), v)
        out = (b - a).cross(d - a).normalized()
        middle = (a + b + c + d) / 4
        if out.dot(middle - Vector((0, middle.y, 0.3))) < 0:
            out = -out
        corners = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        ring = []
        for k, (u, v) in enumerate(corners):
            pu, pv = corners[k - 1]
            nu, nv = corners[(k + 1) % 4]
            for qu, qv in ((pu, pv), (nu, nv)):
                step = 0.10 if qu != u else 0.17
                ring.append(at(u + (qu - u) * step, v + (qv - v) * step))
        skin = [p + out * 0.008 for p in ring]
        m.loft([[p - out * 0.02 for p in ring], skin], color, "body", jitter=0.01)
        m.parts[-1].faces, m.parts[-1].colors = m.parts[-1].faces[-1:], m.parts[-1].colors[-1:]
        # a slanted reflection
        shine = [(0.52, 0.93), (0.70, 0.93), (0.44, 0.07), (0.26, 0.07)]
        glint = [at(u0 + (u1 - u0) * u, v0 + (v1 - v0) * v) + out * 0.012 for u, v in shine]
        m.loft([[p - out * 0.008 for p in glint], glint], shade(color, 0.32), "body", jitter=0)
        m.parts[-1].faces, m.parts[-1].colors = m.parts[-1].faces[-1:], m.parts[-1].colors[-1:]
        for k in range(8):
            strip(m, [skin[k], skin[(k + 1) % 8]], [out, out], 0.022, 0.009, shade(PAINT, -0.35) if color is GLASS_DARK else CHROME, jitter=0)

    window(-1, 1, 0.05, 0.95, 0.06, 0.90, GLASS)
    for s in (1, -1):
        window(2 * s, 3 * s, 0.08, 0.93, 0.05, 0.86, GLASS_DARK)
        window(3 * s, 4 * s, 0.07, 0.84, 0.05, 0.86, GLASS_DARK)
    window(5, -5, 0.14, 0.86, 0.18, 0.84, GLASS_DARK)
    # wipers
    for x in (-0.24, 0.16):
        m.tube([(x, 0.985, -0.535), (x + 0.19, 1.09, -0.468)], 0.006, rgb("2c2b2b"), "body", 3)
        open_ends(m)


def _car_fenders(m, s):
    front = ((-1.605, 0.42, 0.27), (-1.560, 0.60, 0.27), (-1.430, 0.715, 0.27), (-1.200, 0.755, 0.32), (-0.960, 0.700, 0.40), (-0.760, 0.560, 0.48),
             (-0.580, 0.400, 0.56), (-0.380, 0.300, 0.58), (0.10, 0.268, 0.60), (0.50, 0.268, 0.58), (0.660, 0.300, 0.56))
    rear = ((0.600, 0.285, 0.58), (0.660, 0.460, 0.58), (0.790, 0.640, 0.57), (0.980, 0.745, 0.55), (1.180, 0.765, 0.50), (1.390, 0.700, 0.44),
            (1.570, 0.560, 0.38), (1.700, 0.400, 0.36), (1.735, 0.330, 0.34))
    for path, wide in ((front, 0.725), (rear, 0.745)):
        rings = []
        for i, (z, y, inner) in enumerate(path):
            z0, y0, _ = path[max(i - 1, 0)]
            z1, y1, _ = path[min(i + 1, len(path) - 1)]
            along = Vector((0, y1 - y0, z1 - z0)).normalized()
            up = Vector((0, along.z, -along.y))
            flat = path is front and i > 6
            lip = 0.035 if flat else 0.105
            tip = wide - (0.05 if i in (0, len(path) - 1) else 0) - (0.02 if flat else 0)
            mid = inner + (tip - inner) * 0.55
            base = Vector((0, y, z))
            section = ((inner, 0.018 if not flat else 0.0), (mid, 0.022 if not flat else 0.0), (tip - 0.035, -0.008 if not flat else 0.0), (tip, -0.055 if not flat else -0.012),
                       (tip, -lip), (tip - 0.030, -lip), (mid, -0.022), (inner, -0.030))
            rings.append([Vector((x * s, 0, 0)) + base + up * h for x, h in section])
        m.loft(rings, shade(PAINT, -0.05), "body", jitter=0.022)
        drop(m, (-s, 0, 0))
        split(m)


def _car_face(m):
    """A plain radiator with upright bars: no badge."""
    outline = [(-0.135, 0.36), (0.135, 0.36), (0.205, 0.50), (0.212, 0.76), (0.150, 0.880), (0.0, 0.925), (-0.150, 0.880), (-0.212, 0.76), (-0.205, 0.50)]
    lean = lambda y: -1.50 + (y - 0.36) * 0.09
    n = len(outline)
    rings = []
    for k, z in ((1.06, 0.03), (1.10, -0.030), (1.04, -0.052), (0.86, -0.052), (0.86, -0.020)):
        rings.append([(x * k, 0.64 + (y - 0.64) * (k if k > 1 else k + 0.05), lean(y) + z) for x, y in outline])
    m.loft(rings, [CHROME, shade(CHROME, 0.25), shade(CHROME, 0.1), shade(CHROME, -0.4)], "body", jitter=0.02)
    m.parts[-1].colors[-1] = rgb("2b2d30")
    for i in range(7):
        x = -0.138 + i * 0.046
        top = 0.835 + 0.045 * (1 - abs(x) / 0.15)
        low = 0.415 + 0.03 * abs(x) / 0.14
        m.tube([(x, low, lean(low) - 0.030), (x, top, lean(top) - 0.030)], 0.009 if i != 3 else 0.015, shade(CHROME, -0.12 if i != 3 else 0.2), "body", 4)
        open_ends(m)
    lathe(m, (0, 0.925, -1.458), [(0.030, 0), (0.030, 0.018), (0.016, 0.040)], CHROME, "body", 6)
    # headlamps on the inner slopes of the fenders
    for s in (-1, 1):
        at = (0.345 * s, 0.770, -1.40)
        lathe(m, at, [(0.030, -0.170), (0.080, -0.105), (0.112, 0.010)], shade(PAINT, 0.03), "body", 8, (-90, 0, 0), jitter=0.02)
        lathe(m, at, [(0.118, 0.004), (0.120, 0.030), (0.100, 0.038)], CHROME, "body", 8, (-90, 0, 0), jitter=0.02)
        lathe(m, at, [(0.098, 0.036), (0.070, 0.060)], rgb("f0ead2"), "body", 8, (-90, 0, 0), jitter=0.02)
        m.tube([(0.345 * s, 0.70, -1.37), (0.345 * s, 0.60, -1.35)], 0.022, PAINT, "body", 5)
    # bumpers: a gentle bow with two upright horns, and a blank plate
    for z, way in ((-1.735, -1), (1.845, 1)):
        bow = [(-0.735, -0.170), (-0.62, -0.060), (-0.32, -0.008), (0.0, 0.0), (0.32, -0.008), (0.62, -0.060), (0.735, -0.170)]
        rings = []
        for x, back in bow:
            rings.append([(x, y, z + way * (back + d)) for y, d in ((0.340, -0.020), (0.362, 0.004), (0.415, 0.004), (0.437, -0.020))])
        m.loft(rings, shade(CHROME, 0.06), "body", jitter=0.03)
        for x in (-0.27, 0.27):
            if way < 0:
                m.tube([(x, 0.300, z - 0.004), (x, 0.390, z - 0.026), (x, 0.485, z - 0.004)], [0.018, 0.028, 0.016], CHROME, "body", 6)
            m.tube([(x, 0.385, z - way * 0.01), (x, 0.36, z - way * 0.24)], 0.024, rgb("2c2b2b"), "body", 4)
            open_ends(m)
        m.box((0, 0.405 if way < 0 else 0.540, z + way * (0.022 if way < 0 else -0.045)), (0.30, 0.080, 0.014), rgb("2f3133"), "body")


def _car_trim(m):
    line = shade(PAINT, -0.42)
    side = lambda y: 0.672 - 0.017 * (y - 0.50) / 0.40 if y > 0.5 else 0.620 + 0.052 * (y - 0.25) / 0.25

    def wall(z, y):
        """The skin of the doors, following the stations of the hull."""
        k = abs(z - 0.20) / (0.72 if z < 0.2 else 0.75)
        return side(y) - (0.052 if z < 0.2 else 0.012 + 0.013 * max(0.0, (y - 0.5) / 0.4)) * k
    for s in (-1, 1):
        for z, low, high in ((-0.46, 0.44, 0.895), (0.20, 0.30, 0.895), (0.84, 0.70, 0.890)):
            ys = [low, 0.50, high] if low < 0.5 else [low, high]
            strip(m, [(s * (wall(z, y) + 0.001), y, z) for y in ys], [(s, 0, 0)] * len(ys), 0.012, 0.004, line, jitter=0)
        # chrome line under the windows, all the way from the bonnet
        zs = (-1.00, -0.52, 0.20, 0.95, 1.16)
        xs = (0.338, 0.604, 0.657, 0.632, 0.590)
        strip(m, [(s * (x + 0.002), y, z) for z, x, y in zip(zs, xs, (0.830, 0.872, 0.892, 0.888, 0.858))], [(s, 0.15, 0)] * 5, 0.016, 0.007, CHROME, jitter=0)
        for z in (0.09, 0.31):
            y = 0.815
            m.tube([(s * (wall(z, y) - 0.005), y, z), (s * (wall(z, y) + 0.030), y, z), (s * (wall(z, y) + 0.030), y, z - 0.095 if z < 0.2 else z + 0.095)], 0.011, CHROME, "body", 4)
        # bonnet louvres
        for i in range(6):
            z = -1.04 + i * 0.066
            x = 0.341 + (0.610 - 0.341) * (z + 1.05) / 0.53
            m.box((s * (x + 0.002), 0.700, z), (0.018, 0.120, 0.022), line, "body", (0, 27 * s, 1.5 * s))
            drop(m, (-s, 0, 0), 0.8)
            drop(m, (0, -1, 0))
        # a round mirror, a tail lamp, a door hinge
        m.tube([(0.60 * s, 0.945, -0.44), (0.695 * s, 1.010, -0.47)], 0.009, CHROME, "body", 4)
        lathe(m, (0.72 * s, 1.035, -0.47), [(0.030, -0.018), (0.056, 0.002), (0.050, 0.010)], CHROME, "body", 8, (90, 0, 0))
        lathe(m, (0.60 * s, 0.600, 1.545), [(0.034, -0.05), (0.040, 0.020), (0.026, 0.034)], rgb("c2473a"), "body", 6, (90, 0, 0))
    # a crease along the bonnet and the spare wheel under its cover on the tail
    strip(m, [(0, 0.905, -1.47), (0, 0.957, -1.05), (0, 0.994, -0.56)], [(0, 1, 0)] * 3, 0.018, 0.006, CHROME, jitter=0)
    lathe(m, (0, 0.735, 1.640), [(0.250, -0.09), (0.265, -0.02), (0.250, 0.030), (0.190, 0.055), (0.080, 0.062)], [shade(PAINT, k) for k in (-0.08, -0.02, 0.04, 0.02)],
          "body", 12, (62, 0, 0), jitter=0.02)
    hide_bands(m, 12, 0)
    drop(m, rotation((62, 0, 0)) @ Vector((0, -1, 0)))
    lathe(m, (0, 0.735, 1.640), [(0.075, 0.058), (0.060, 0.082)], CHROME, "body", 8, (62, 0, 0))
    m.tube([(-0.30, 0.300, 1.30), (-0.30, 0.285, 1.84)], 0.022, shade(IRON, 0.1), "body", 4)


def main():
    for build in (horse_cart, bicycle, civilian_car):
        save(build.__name__, *build())


if __name__ == "__main__":
    main()
