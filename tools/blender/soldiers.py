"""Builds the other soldiers of both armies on the skeleton of soldier.py, after docs/references.

    blender -b --python-exit-code 1 -P tools/blender/soldiers.py

Writes assets/models/<name>.glb for every name in PEOPLE. A person is a Body dressed by the functions below:
clothes lie on the trunk (Body.front, back, spot); gear is modelled at the origin, facing -z, and placed with Body.at.
"""

import math
import os
import sys
from contextlib import contextmanager

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, low_poly_faces, oval, rgb, rotation, shade, write_glb  # noqa: E402
from soldier import (  # noqa: E402
    BONES,
    BOOT,
    BRASS,
    CANVAS,
    GUNMETAL,
    HAIR,
    HELMET,
    LEATHER,
    NOSE,
    OUT,
    SKIN,
    SKULL,
    SOLE,
    STEEL,
    TORSO,
    TROUSER,
    WOOD,
    WOOL,
    boot,
    collar,
    collar_point,
    ear,
    eye,
    nose,
    palm,
    shoulder_tab,
    skull,
)

WEBBING = rgb("85704a")
GAITER = rgb("a08d61")
LINEN = rgb("cfc3a6")
WHITE = rgb("dfdcd0")
JACKET = rgb("70422f")
GLOVE = rgb("5a3526")
RED = rgb("c8242c")
GLASS = rgb("9fb4bd")
BLUSH = rgb("dd7a5f")

FIELD = rgb("586a72")  # the other army
FIELD_DARK = rgb("4b5a62")
FIELD_HELMET = rgb("4f6067")
NAVY = rgb("323f4d")
WORK = rgb("5a5d61")
BLACK = rgb("2f2f34")
TANK_BLACK = rgb("2a2b30")
CLOTH = rgb("827f6a")
CAP_GREY = rgb("5f6267")
GREY_BOOT = rgb("302f33")
GREY_SOLE = rgb("222126")
APRON_LEATHER = rgb("443a35")
DARK_HAIR = rgb("3a2a22")

ANY = "chest"  # gear gets its bone from Body.at


def smooth(k):
    k = max(0.0, min(1.0, k))
    return k * k * (3 - 2 * k)


def sway(x):
    """Weights for things hanging from the belt on the side of x."""
    return {"hips": 0.65, "thigh_r" if x > 0 else "thigh_l": 0.35}


def drape(p, start, depth, right, shins):
    """Weights for cloth hanging over the legs: hips at the top, then the thighs, and a little of the shins at the hem.
    right: how much belongs to the right leg; shins: their share at knee height."""
    t = 0.95 * smooth((start - p.y) / depth)
    low = t * shins * smooth((0.52 - p.y) / 0.16)
    return {"hips": 1 - t, "thigh_r": (t - low) * right, "thigh_l": (t - low) * (1 - right), "shin_r": low * right,
            "shin_l": low * (1 - right)}


class Spot:
    """A place on the clothes and the way out of them."""

    def __init__(self, point, normal):
        self.point, self.normal = Vector(point), Vector(normal).normalized()


class Body(Model):
    def __init__(self, seed, rows=TORSO):
        """rows: height, half width, half depth and an optional shift back, from the bottom up."""
        super().__init__(BONES, seed)
        self.rows = [tuple(r) + (0.0,) * (4 - len(r)) for r in rows]

    def ring(self, y, grow=0.0):
        rows = self.rows
        y = max(rows[0][0], min(rows[-1][0], y))
        i = next(i for i in range(1, len(rows)) if y <= rows[i][0])
        k = (y - rows[i - 1][0]) / (rows[i][0] - rows[i - 1][0])
        a, b, z = (p + (q - p) * k for p, q in zip(rows[i - 1][1:], rows[i][1:]))
        return oval(y, a + grow, b + grow, 0, z, 14, 2.8)

    def _hit(self, y, start, way):
        """Where a ray in the horizontal plane leaves the body."""
        ring = self.ring(y)
        best = None
        for i, p in enumerate(ring):
            q = ring[(i + 1) % len(ring)]
            edge = q - p
            det = way.x * edge.z - way.z * edge.x
            if abs(det) < 1e-9:
                continue
            t = ((p.x - start.x) * edge.z - (p.z - start.z) * edge.x) / det
            s = ((p.x - start.x) * way.z - (p.z - start.z) * way.x) / det
            if t > 0 and -1e-6 <= s <= 1 + 1e-6 and (best is None or t > best[0]):
                best = (t, Vector((edge.z, 0, -edge.x)).normalized())
        t, normal = best
        point = start + way * t
        point.y = y
        return point, normal if normal.dot(way) > 0 else -normal

    def _spot(self, y, start, way, out):
        point, normal = self._hit(y, start, way)
        low, _ = self._hit(y - 0.02, start, way)
        high, _ = self._hit(y + 0.02, start, way)
        lean = (low - high).dot(normal) / max((high - low).y, 1e-3)
        normal = (normal + Vector((0, lean, 0))).normalized()
        return Spot(point + normal * out, normal)

    def spot(self, angle, y, out=0.0):
        """angle: 0 in front, 90 on the right, 180 behind."""
        a = math.radians(angle)
        return self._spot(y, Vector(), Vector((math.sin(a), 0, -math.cos(a))), out)

    def front(self, x, y, out=0.0, way=-1):
        limit = max(p.x for p in self.ring(y)) * 0.98
        return self._spot(y, Vector((max(-limit, min(limit, x)), 0, 0)), Vector((0, 0, way)), out)

    def back(self, x, y, out=0.0):
        return self.front(x, y, out, 1)

    @contextmanager
    def at(self, spot, bone, roll=0.0, lean=0.0, flip=False, upright=False):
        """Puts whatever is added inside, modelled at the origin and facing -z, on the spot."""
        first = len(self.parts)
        yield
        n = spot.normal
        yaw = math.degrees(math.atan2(-n.x, -n.z))
        tilt = 0.0 if upright else math.degrees(math.asin(max(-1.0, min(1.0, n.y))))
        turn = rotation((0, yaw, 0)) @ rotation((tilt + lean, 0, 0)) @ rotation((0, 0, roll))
        for part in self.parts[first:]:
            part.verts = [spot.point + turn @ Vector((-v.x if flip else v.x, v.y, v.z)) for v in part.verts]
            if flip:
                part.faces = [tuple(reversed(f)) for f in part.faces]
            part.weights = [{bone: 1.0} if isinstance(bone, str) else bone] * len(part.verts)

    def lay(self, spots, width, color, bone="chest", thick=0.006):
        """A strap along the spots."""
        self.ribbon([s.point for s in spots], [s.normal for s in spots], width, thick, color, bone)

    def sheet(self, points, color, bone="chest", out=0.012, side="front"):
        """A flat piece of cloth on the trunk: points are (x, y) or (x, y, extra distance)."""
        look = self.front if side == "front" else self.back
        rings = [[look(p[0], p[1], o + (p[2] if len(p) > 2 else 0)).point for p in points] for o in (-0.004, out)]
        self.loft(rings, color, bone)

    def cloth(self, grid, color, lining, weigh, thick=0.012):
        """A thin curtain through a grid of spots, rows from the top; weigh(point) gives the bone weights."""
        rows, cols = len(grid), len(grid[0])
        outer = [s.point for row in grid for s in row]
        inner = [s.point - s.normal * thick for row in grid for s in row]
        n = rows * cols
        faces, colors = [], []
        for r in range(rows - 1):
            for c in range(cols - 1):
                a, b, d, e = r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c
                faces += [(a, b, d, e), (n + e, n + d, n + b, n + a)]
                colors += [color, lining]
        edge = [c for c in range(cols)] + [r * cols + cols - 1 for r in range(1, rows)]
        edge += [(rows - 1) * cols + c for c in range(cols - 2, -1, -1)] + [r * cols for r in range(rows - 2, 0, -1)]
        for i, a in enumerate(edge):
            b = edge[(i + 1) % len(edge)]
            faces.append((b, a, n + a, n + b))
            colors.append(shade(color, -0.15))
        verts = outer + inner
        self.add(verts, faces, colors, [weigh(v) for v in verts], jitter=0.05)


# --- faces ------------------------------------------------------------------------------------------------


def face(m, skin=SKIN, hair=HAIR, brow=(-7, 0.022, 0.0), stern=False, mouth="flat", jaw=1.0, stubble=0.0, cheeks=False,
         nose_size=(1.0, 1.0), nose_color=NOSE, ears=True, eyes=True, neck=0.0, brow_color=None):
    """brow: turn (positive frowns), thickness and lift; jaw: width of the lower face; stubble: 0 to 1."""
    rows = [(y, a * (jaw if y < 1.46 else (1 + jaw) / 2 if y < 1.6 else 1), b * (1 + (jaw - 1) * 0.35 * (y < 1.46)),
             z) for y, a, b, z in SKULL]
    beard = tuple(s * (1 - stubble) + h * stubble for s, h in zip(skin, rgb("6f6660")))
    skull(m, [beard, beard, shade(beard, 0.03), skin, skin], hair, rows, neck, 1.526)
    for x in (-1, 1):
        if ears:
            ear(m, x, skin)
        if eyes:
            eye(m, x)
            if stern:
                m.box((0.060 * x, 1.517, -0.153), (0.052, 0.018, 0.020), shade(skin, -0.12), "head", (0, 0, 10 * x))
            m.box((0.066 * x, 1.540 + brow[2], -0.153), (0.074, brow[1], 0.026), brow_color or hair, "head",
                  (0, -8 * x, brow[0] * x), (0.94, 1))
        if cheeks:
            m.box((0.092 * x, 1.446, -0.139), (0.056, 0.036, 0.012), BLUSH, "head", (0, -20 * x, 0), bevel=0.010,
                  jitter=0.02)
    nose(m, nose_color, *nose_size)
    lip = shade(NOSE, -0.32)
    if mouth:
        bend = {"flat": 0.0, "frown": -0.009, "smile": 0.007}[mouth]
        z = -0.147 - 0.10 * max(0.0, jaw - 1)
        m.tube([(-0.036, 1.390 + bend, z), (0, 1.390, z - 0.007), (0.036, 1.390 + bend, z)], [0.004, 0.006, 0.004], lip,
               "head", 4)


MOUSTACHES = {  # points from the middle outwards: x, y, z, and how thick sideways and upwards
    "classic": [(0, 1.426, -0.163, 0.016, 0.020), (0.040, 1.424, -0.166, 0.022, 0.026),
                (0.075, 1.408, -0.156, 0.018, 0.020), (0.103, 1.388, -0.138, 0.004, 0.005)],
    "handlebar": [(0, 1.424, -0.163, 0.012, 0.014), (0.035, 1.420, -0.168, 0.016, 0.018),
                  (0.075, 1.406, -0.160, 0.013, 0.013), (0.108, 1.417, -0.143, 0.009, 0.009),
                  (0.130, 1.446, -0.128, 0.003, 0.003)],
    "walrus": [(0, 1.424, -0.166, 0.020, 0.022), (0.045, 1.420, -0.174, 0.027, 0.030),
               (0.090, 1.400, -0.162, 0.023, 0.025), (0.125, 1.408, -0.138, 0.012, 0.014),
               (0.134, 1.430, -0.126, 0.004, 0.005)],
    "droopy": [(0, 1.428, -0.160, 0.013, 0.014), (0.032, 1.420, -0.164, 0.018, 0.021),
               (0.064, 1.392, -0.156, 0.017, 0.022), (0.082, 1.362, -0.142, 0.008, 0.012)],
}


def moustache(m, style, color=HAIR):
    for x in (-1, 1):
        points = MOUSTACHES[style]
        m.tube([(p[0] * x, p[1], p[2]) for p in points], [p[3:] for p in points], color, "head", 6)


def beard(m, color=HAIR):
    """A shell around the jaw: high at the ears, low in front of the mouth."""

    def edge(y_front, y_side, a, b, z):
        ring = oval(0, a, b, 0, z, 14, 2.6)
        for p in ring:
            k = smooth((-p.z / b - 0.35) / 0.5)
            p.y = y_side + (y_front - y_side) * k
        return ring

    rings = [oval(1.214, 0.030, 0.024, 0, -0.118, 14), oval(1.244, 0.092, 0.070, 0, -0.092, 14, 2.4),
             oval(1.305, 0.140, 0.126, 0, -0.048, 14, 2.5), edge(1.352, 1.375, 0.164, 0.158, -0.012),
             edge(1.392, 1.480, 0.162, 0.150, -0.008), edge(1.386, 1.480, 0.145, 0.135, -0.006)]
    m.loft(rings, [shade(color, -0.10), shade(color, -0.04), color, shade(color, 0.05), color], "head", jitter=0.09)
    m.box((0, 1.384, -0.160), (0.058, 0.014, 0.016), shade(NOSE, -0.10), "head", bevel=0.004)


def glasses(m, color=DARK_HAIR, only=None):
    """Round glasses; only=-1 makes a monocle on the left eye."""
    for x in (-1, 1) if only is None else (only,):
        circle = [math.tau * i / 10 for i in range(11)]
        m.tube([(0.062 * x + 0.041 * math.cos(a), 1.494 + 0.041 * math.sin(a), -0.172) for a in circle], 0.0055, color,
               "head", 4)
        if only is None:
            m.tube([(0.102 * x, 1.500, -0.170), (0.158 * x, 1.500, -0.110), (0.168 * x, 1.495, 0.000)], 0.0045, color,
                   "head", 4)
    if only is None:
        m.tube([(-0.024, 1.502, -0.176), (0, 1.510, -0.180), (0.024, 1.502, -0.176)], 0.005, color, "head", 4)


def monocle(m):
    lens = [(0.062, 1.494, z) for z in (-0.140, -0.158)]
    m.tube([(-p[0], p[1], p[2]) for p in lens], 0.039, rgb("d9dcd6"), "head", 10, jitter=0.01)
    m.tube([(-0.060, 1.492, -0.150), (-0.060, 1.492, -0.166)], (0.013, 0.017), rgb("1f1a18"), "head", 6, jitter=0)
    glasses(m, STEEL, -1)
    m.tube([(-0.103, 1.490, -0.170), (-0.128, 1.430, -0.150), (-0.134, 1.360, -0.140), (-0.110, 1.300, -0.120)], 0.004,
           GUNMETAL, "head", 4)


def round_goggles(m):
    for x in (-1, 1):
        m.tube([(0.062 * x, 1.496, -0.130), (0.062 * x, 1.496, -0.184)], [0.052, 0.050], STEEL, "head", 10)
        m.tube([(0.062 * x, 1.496, -0.170), (0.062 * x, 1.496, -0.188)], 0.039, rgb("4d5a61"), "head", 10, jitter=0.02)
        m.box((0.062 * x + 0.012, 1.510, -0.189), (0.012, 0.026, 0.004), rgb("a7b7bd"), "head", (0, 0, -35))
        m.box((0.140 * x, 1.500, -0.080), (0.012, 0.030, 0.130), BLACK, "head", (0, -20 * x, 0))
    m.box((0, 1.502, -0.172), (0.030, 0.016, 0.020), BLACK, "head")


def pipe(m):
    m.tube([(-0.024, 1.390, -0.156), (-0.060, 1.374, -0.186), (-0.088, 1.352, -0.206)], [0.007, 0.008, 0.012],
           rgb("4a2d1f"), "head", 6)
    bowl = ((1.336, 0.014), (1.352, 0.025), (1.402, 0.027))
    m.loft([oval(y, r, r, -0.098, -0.212, 8) for y, r in bowl], rgb("5d3825"), "head")
    m.loft([oval(y, 0.019, 0.019, -0.098, -0.212, 8) for y in (1.395, 1.405)], rgb("2a1c16"), "head")


# --- headgear ---------------------------------------------------------------------------------------------


def hat_ring(a, b, height, z=0.0, tilt=0.0, sides=16, square=2.0):
    """height: a number, or a function of the angle (0 in front, 180 behind) in degrees; tilt lifts the front."""
    ring = oval(0, a, b, 0, z, sides, square)
    for p in ring:
        angle = abs(math.degrees(math.atan2(p.x, -(p.z - z))))
        p.y = (height(angle) if callable(height) else height) - p.z * tilt
    return ring


def visor(m, color, y, r, z, length, drop, reach=62, thick=0.010):
    """A peak in front of a cap."""
    rings = []
    for i in range(9):
        a = math.radians(-reach + 2 * reach * i / 8)
        k = math.cos(a * 90 / (reach + 12))
        s, c = math.sin(a), -math.cos(a)
        inner = Vector((s * (r - 0.012), y, z + c * (r - 0.012)))
        outer = Vector((s * (r + length * k * 0.55), y - drop * k, z + c * (r + length * k)))
        rings.append([inner + Vector((0, thick, 0)), outer + Vector((0, thick * 0.6, 0)), outer, inner])
    m.loft(rings, color, "head", jitter=0.03)


def pot_helmet(m, color=HELMET, band=True, chin=True):
    t = 0.10
    dome = [(1.535, 0.190, 0.205), (1.523, 0.204, 0.224), (1.531, 0.206, 0.226), (1.562, 0.187, 0.202),
            (1.625, 0.182, 0.196), (1.680, 0.158, 0.170), (1.722, 0.113, 0.122), (1.746, 0.050, 0.054)]
    looks = [shade(color, -0.30), shade(color, -0.12), shade(color, -0.04), color, shade(color, 0.02),
             shade(color, 0.05), shade(color, 0.08)]
    m.loft([hat_ring(a, b, y, 0.006, t) for y, a, b in dome], looks, "head", bottom=shade(color, -0.45), jitter=0.06)
    if band:
        m.loft([hat_ring(0.192, 0.207, y, 0.006, t) for y in (1.556, 1.568)], WEBBING, "head")
    if chin:
        for x in (-1, 1):
            m.ribbon([(0.176 * x, 1.545, -0.030), (0.186 * x, 1.440, -0.034), (0.181 * x, 1.372, -0.030)],
                     [(x, 0, 0)] * 3, 0.020, 0.005, LEATHER, "head")
            m.box((0.182 * x, 1.375, -0.031), (0.016, 0.028, 0.026), BRASS, "head")


def flared_helmet(m, color=FIELD_HELMET, chin=True, band=False):
    def rim(front, side, behind):
        def height(angle):
            if angle < 90:
                return front + (side - front) * smooth((angle - 32) / 50)
            return side + (behind - side) * smooth((angle - 90) / 90)

        return height

    rings = [hat_ring(0.180, 0.200, rim(1.568, 1.520, 1.500), 0.010),
             hat_ring(0.226, 0.246, rim(1.552, 1.468, 1.436), 0.016),
             hat_ring(0.229, 0.250, rim(1.560, 1.476, 1.444), 0.016),
             hat_ring(0.200, 0.216, rim(1.578, 1.536, 1.514), 0.008), hat_ring(0.188, 0.203, 1.602, 0.004),
             hat_ring(0.180, 0.196, 1.655, 0.004), hat_ring(0.154, 0.168, 1.706, 0.006),
             hat_ring(0.108, 0.118, 1.744, 0.008), hat_ring(0.046, 0.050, 1.765, 0.008)]
    looks = [shade(color, -0.40), shade(color, -0.18), shade(color, -0.06), shade(color, -0.02), color,
             shade(color, 0.03), shade(color, 0.07), shade(color, 0.11)]
    m.loft(rings, looks, "head", bottom=shade(color, -0.5), jitter=0.06)
    for x in (-1, 1):
        m.tube([(0.168 * x, 1.628, -0.085), (0.188 * x, 1.628, -0.095)], 0.011, shade(color, 0.12), "head", 6)
        if chin:
            strap = [(0.166 * x, 1.500, -0.040), (0.160 * x, 1.420, -0.050), (0.140 * x, 1.352, -0.062),
                     (0.090 * x, 1.306, -0.085), (0, 1.290, -0.100)]
            m.ribbon(strap, [(x, 0, 0), (x, 0, 0), (x, -0.5, 0), (x, -1.4, -0.2), (0, -1, -0.2)], 0.022, 0.007, BLACK,
                     "head")
            m.box((0.163 * x, 1.405, -0.052), (0.012, 0.030, 0.032), STEEL, "head", (0, 0, -8 * x))
    if band:
        m.loft([hat_ring(0.192, 0.208, y, 0.004) for y in (1.602, 1.632)], BLACK, "head")


def officer_cap(m, color, band, piping, disc, peak, dark):
    t = 0.16
    m.loft([hat_ring(0.171, 0.176, y, 0.012, t) for y in (1.535, 1.592)], band, "head", bottom=shade(dark, -0.3))
    m.loft([hat_ring(0.175, 0.180, y, 0.012, t) for y in (1.532, 1.550)], piping, "head")
    crown = [(1.588, 0.172, 0.178, 0.012), (1.655, 0.228, 0.226, 0.012), (1.668, 0.229, 0.227, 0.012),
             (1.700, 0.170, 0.172, 0.006), (1.716, 0.070, 0.075, 0.000)]
    m.loft([hat_ring(a, b, y, z, t * 1.35) for y, a, b, z in crown],
           [shade(color, -0.10), shade(color, 0.12), shade(color, 0.03), shade(color, 0.08)], "head", jitter=0.06)
    visor(m, peak, 1.560, 0.176, 0.012, 0.075, 0.034)
    m.tube([(0, 1.608, -0.158), (0, 1.612, -0.186)], 0.022, disc, "head", 8)


def work_cap(m, color, flaps=False):
    """A field cap with a peak; flaps: a band folded up around it."""
    m.loft([hat_ring(0.170, 0.176, 1.535, 0.010, 0.10), hat_ring(0.171, 0.176, 1.590, 0.010, 0.10),
            hat_ring(0.168, 0.172, 1.655, 0.008, 0.02), hat_ring(0.140, 0.142, 1.690, 0.006),
            hat_ring(0.060, 0.060, 1.700, 0.004)], [shade(color, -0.04), color, shade(color, 0.05), shade(color, 0.10)],
           "head", bottom=shade(color, -0.4), jitter=0.06)
    if flaps:

        def fold(angle):
            return 1.622 - 0.022 * smooth((angle - 20) / 50)

        m.loft([hat_ring(0.177, 0.183, 1.536, 0.010, 0.10), hat_ring(0.180, 0.186, fold, 0.010, 0.10)],
               shade(color, 0.07), "head")
        m.box((0, 1.600, -0.180), (0.030, 0.046, 0.012), shade(color, -0.05), "head")
        for y in (1.610, 1.590):
            m.tube([(0, y, -0.182), (0, y, -0.191)], 0.007, STEEL, "head", 6)
    else:
        m.loft([hat_ring(0.174, 0.180, y, 0.010, 0.10) for y in (1.536, 1.562)], shade(color, 0.07), "head")
    visor(m, shade(color, 0.02), 1.558, 0.178, 0.010, 0.066, 0.026)


def side_cap(m, color, piping=None):
    """A folded forage cap: a ridge from front to back, pointed at both ends."""

    def ring(a, b, height, z, tilt=0.0):
        fresh = []  # like hat_ring, but with a corner exactly in front
        for i in range(16):
            c, d = math.cos(math.tau * i / 16), math.sin(math.tau * i / 16)
            k = (abs(c) ** 1.75 + abs(d) ** 1.75) ** (-1 / 1.75)
            p = Vector((a * c * k, 0, z + b * d * k))
            angle = abs(math.degrees(math.atan2(p.x, -(p.z - z))))
            p.y = (height(angle) if callable(height) else height) - p.z * tilt
            fresh.append(p)
        return fresh

    def fold(angle):
        return 1.600 + 0.066 * (abs(angle - 90) / 90) ** 1.3

    def ridge(angle):
        return 1.738 - 0.016 * abs(math.cos(math.radians(angle))) ** 4

    m.loft([ring(0.172, 0.190, 1.545, 0.008, 0.10), ring(0.158, 0.196, 1.610, 0.008, 0.10),
            ring(0.096, 0.186, 1.690, 0.008, 0.06), ring(0.014, 0.150, ridge, 0.008, 0.04)],
           [shade(color, -0.16), shade(color, -0.12), shade(color, 0.02)], "head", bottom=shade(color, -0.4),
           jitter=0.05)
    m.loft([ring(0.179, 0.198, 1.540, 0.008, 0.10), ring(0.170, 0.208, fold, 0.008, 0.10)], shade(color, 0.08), "head",
           jitter=0.05)
    m.loft([ring(0.171, 0.209, lambda a: fold(a) - 0.002, 0.008, 0.10),
            ring(0.166, 0.204, lambda a: fold(a) + 0.007, 0.008, 0.10)], piping or shade(color, -0.30), "head",
           jitter=0)


def chef_hat(m, color=WHITE, droop=0.0):
    """droop: how far the top hangs to the right."""

    def puff(radius, y, wave):
        ring = oval(0, radius, radius, 0, 0.008, 16)
        for i, p in enumerate(ring):
            k = 1 - wave * (i % 2)
            p.x, p.z = p.x * k, 0.008 + (p.z - 0.008) * k
            p.y = y + 0.012 * (i % 2) - droop * 0.9 * smooth((p.x + 0.05) / 0.25) * 0.55 + droop * 0.25
            p.x += droop * 0.75 * smooth((y - 1.62) / 0.12)
        return ring

    m.loft([hat_ring(0.177, 0.182, 1.545, 0.008, 0.06), hat_ring(0.180, 0.186, 1.640, 0.008, 0.02)], color, "head",
           bottom=shade(color, -0.35), jitter=0.015)
    m.loft([puff(0.168, 1.632, 0.0), puff(0.232, 1.668, 0.08), puff(0.246, 1.712, 0.12), puff(0.208, 1.752, 0.10),
            puff(0.100, 1.778, 0.0)], [shade(color, -0.12), shade(color, -0.03), color, shade(color, 0.2)], "head",
           jitter=0.06)


def goggles(m, y, z, frame, lean=12):
    """Pushed up on the forehead."""
    for x in (-1, 1):
        spot = Spot((0.056 * x, y, z), rotation((lean, 0, 0)) @ Vector((0.30 * x, 0, -1)))
        with m.at(spot, "head", roll=-6 * x):
            m.box((0, 0, -0.008), (0.112, 0.078, 0.040), frame, ANY, bevel=0.018)
            m.box((0, 0, -0.028), (0.084, 0.052, 0.012), GLASS, ANY, bevel=0.012, jitter=0.02)
            m.box((-0.016, 0.004, -0.0355), (0.014, 0.036, 0.003), shade(GLASS, 0.5), ANY, (0, 0, -22))


def tanker_helmet(m, color=JACKET):
    def hood(front, side, behind):
        def height(angle):
            return front if angle < 48 else side if angle < 125 else behind

        return height

    rings = [hat_ring(0.166, 0.166, hood(1.562, 1.365, 1.385), 0.012),
             hat_ring(0.180, 0.180, hood(1.556, 1.358, 1.378), 0.012),
             hat_ring(0.184, 0.186, hood(1.585, 1.470, 1.470), 0.012), hat_ring(0.182, 0.186, 1.600, 0.010),
             hat_ring(0.170, 0.176, 1.660, 0.010), hat_ring(0.136, 0.142, 1.712, 0.010),
             hat_ring(0.080, 0.086, 1.742, 0.010), hat_ring(0.030, 0.032, 1.750, 0.010)]
    m.loft(rings, [shade(color, -0.4), shade(color, -0.12), color, color, shade(color, 0.04), shade(color, 0.08),
                   shade(color, 0.10)], "head", bottom=shade(color, -0.5), jitter=0.07)
    ridge = [(0, 1.600, -0.180), (0, 1.664, -0.172), (0, 1.720, -0.135), (0, 1.752, -0.075), (0, 1.758, 0.010),
             (0, 1.752, 0.095), (0, 1.720, 0.155), (0, 1.664, 0.192), (0, 1.560, 0.202), (0, 1.440, 0.200)]
    m.ribbon(ridge, [(p[0], p[1] - 1.58, p[2] - 0.01) for p in ridge], 0.040, 0.007, shade(color, -0.16), "head")
    for x in (-1, 1):
        m.tube([(0.170 * x, 1.462, 0.012), (0.196 * x, 1.462, 0.012), (0.222 * x, 1.462, 0.012)], [0.070, 0.070, 0.050],
               shade(color, -0.35), "head", 10)
        m.ribbon([(0.172 * x, 1.560, -0.100), (0.160 * x, 1.420, -0.092), (0.140 * x, 1.310, -0.072)],
                 [(x, 0, -0.7)] * 3, 0.030, 0.007, WEBBING, "head")
    m.loft([hat_ring(0.190, 0.194, y, 0.010) for y in (1.598, 1.630)], WEBBING, "head")
    goggles(m, 1.632, -0.196, rgb("6d5a42"))


def headphones(m):
    arc = [math.radians(a) for a in range(0, 181, 18)]
    band = [(0.205 * math.cos(a), 1.520 + 0.232 * math.sin(a), 0.012) for a in arc]
    m.tube(band, 0.009, GUNMETAL, "head", 5)
    for x in (-1, 1):
        m.tube([(0.160 * x, 1.470, 0.006), (0.200 * x, 1.470, 0.006)], (0.062, 0.070), BLACK, "head", 10)
        m.tube([(0.196 * x, 1.470, 0.006), (0.222 * x, 1.470, 0.006)], [0.046, 0.036], GUNMETAL, "head", 8)
        m.tube([(0.205 * x, 1.420, 0.000), (0.190 * x, 1.340, -0.060), (0.130 * x, 1.275, -0.110),
                (0.070 * x, 1.262, -0.150)], 0.005, BLACK, "head", 4)


# --- clothes ----------------------------------------------------------------------------------------------


def trunk(m, color, trousers=None, until=0.0):
    """trousers: their colour below the belt, for clothes tucked in; until: where the cloth ends."""
    rows = [r for r in m.rows if r[0] >= until]
    colors = [trousers if trousers and r[0] < 0.83 else color for r in rows[:-1]]
    m.loft([m.ring(r[0]) for r in rows], colors, ["hips" if r[0] < 0.9 else "chest" for r in rows],
           bottom=shade(color, -0.5))


def tucked(width=1.0, belly=0.0):
    """Trunk rows for a shirt tucked into trousers."""
    rows = [(0.605, 0.040, 0.060), (0.650, 0.110, 0.096), (0.705, 0.200, 0.124), (0.770, 0.214, 0.150),
            (0.835, 0.204, 0.157), (0.870, 0.212, 0.166)] + TORSO[3:]
    return shape(rows, width, belly)


def shape(rows, width=1.0, belly=0.0):
    out = []
    for y, a, b in rows:
        bulge = belly * math.exp(-(((y - 0.90) / 0.14) ** 2))
        out.append((y, a * width + bulge * 0.35, b * width + bulge / 2, -bulge / 2))
    return out


def apron_rows(rows, a, b, shift=0.0):
    """The same trunk with room for the legs under the apron."""
    return [(0.340, a, b, shift)] + [r for r in rows if r[0] > 0.72]


def coat_rows(hem, width=1.0, a=0.262, b=0.216):
    return shape([(hem, a / width, b / width)] + TORSO[1:], width)


def band(m, low, high, out, color, bone="hips"):
    m.loft([m.ring(y, out) for y in (low, high)], color, bone)


def belt(m, color, buckle, big=False, low=0.832):
    band(m, low, low + 0.050, 0.012, color)
    with m.at(m.front(0, low + 0.025, 0.012), "hips"):
        w, h = (0.072, 0.056) if big else (0.062, 0.060)
        m.box((0, 0, -0.005), (w, h, 0.014), buckle, ANY, bevel=0.008)
        if big:
            m.tube([(0, 0, -0.010), (0, 0, -0.015)], 0.017, shade(buckle, 0.15), ANY, 8)
        else:
            m.box((0, 0, -0.011), (w * 0.52, h * 0.5, 0.008), color, ANY)


def buttons(m, xs, ys, color, r=0.012, out=0.0):
    for x in xs:
        for y in ys:
            with m.at(m.front(x, y, out), "chest" if y > 0.90 else "hips"):
                m.tube([(0, 0, 0.004), (0, 0, -0.012)], r, color, ANY, 6)


def seam(m, x, low, high, color, side="front"):
    look = m.front if side == "front" else m.back
    ys = sorted({y for y in (low, 0.95, 1.08, 1.18, high) if low <= y <= high})
    m.lay([look(x, y, 0.001) for y in ys], 0.012, shade(color, -0.18), thick=0.004)


def pocket(m, x, y, color, button, size=(0.100, 0.110), bone="chest", box=True):
    with m.at(m.front(x, y), bone):
        w, h = size
        if box:
            m.box((0, 0, -0.004), (w, h, 0.022), shade(color, -0.05), ANY, bevel=0.010)
        m.box((0, h * 0.36, -0.012), (w + 0.008, 0.040, 0.020), shade(color, 0.06), ANY, bevel=0.008)
        m.tube([(0, h * 0.30, -0.018), (0, h * 0.30, -0.028)], 0.009, button, ANY, 6)


def points(m, color):
    """The collar of a tunic or a shirt, buttoned up."""
    collar(m, color)
    for x in (-1, 1):
        collar_point(m, x, color)


def lapels(m, color, shirt, depth=0.13, wide=0.125, tie=None, look=0.07, flaps=True):
    """An open collar with a shirt under it."""
    collar(m, color)
    low = 1.262 - depth
    chest = lambda p: {"chest": 1.0}  # noqa: E731
    ys = [1.272 - (1.272 - low) * i / 4 for i in range(5)]
    m.cloth([[m.front(x * (0.082 - 0.070 * i / 4), y, 0.005) for x in (1, 0, -1)] for i, y in enumerate(ys)], shirt,
            shade(shirt, -0.3), chest)
    if tie:
        m.cloth([[m.front(x * w, y, 0.012) for x in (1, 0, -1)] for y,
                 w in zip(ys, (0.013, 0.015, 0.018, 0.020, 0.006))], tie, tie, chest, 0.010)
        m.box((0, 1.268, -0.124), (0.032, 0.030, 0.022), shade(tie, 0.06), "chest", (25, 0, 0), (1.25, 1))
    for x in (-1, 1):
        # the lapel lies on the chest, the collar over it
        edge = [(1.262, 0.066, 0.100), (1.215, 0.050, 0.108), (1.172, 0.036, wide), (low + 0.045, 0.018, wide * 0.62),
                (low - 0.012, 0.000, 0.022)]
        m.cloth([[m.front(a * x, y, 0.012), m.front(b * x, y, 0.016)] for y, a, b in edge], shade(color, look), color,
                chest, 0.014)
        if flaps:
            flap = [(0.040, 1.312, -0.090), (0.098, 1.318, -0.048), (wide + 0.022, 1.252, -0.086),
                    (wide - 0.010, 1.200, -0.156), (0.058, 1.236, -0.146)]
            top = [Vector((px * x, py, pz - 0.012)) for px, py, pz in flap]
            m.loft([[p + Vector((0, -0.008, 0.022)) for p in top], top], shade(color, look + 0.04), "chest")


def big_collar(m, color, wide=1.0):
    """A greatcoat's collar, standing wide around the neck."""
    for x in (-1, 1):
        flap = [(0.010, 1.315, 0.118), (0.100, 1.325, 0.080), (0.124, 1.330, 0.000), (0.116, 1.318, -0.068),
                (0.062, 1.270, -0.138)]
        low = [(0.010, 1.225, 0.160), (0.130, 1.232, 0.118), (0.186, 1.238, 0.004), (0.176, 1.224, -0.104),
               (0.088, 1.178, -0.192)]
        rings = []
        for (a, b, c), (d, e, f) in zip(flap, low):
            d, f = d * wide, f * wide
            rings.append([Vector((a * x, b, c)), Vector((d * x, e, f)), Vector((d * x * 0.96, e - 0.014, f * 0.94)),
                          Vector((a * x * 0.88, b - 0.012, c * 0.86))])
        m.loft(rings, color, "chest", jitter=0.06)


def skirt(m, color, hem, split=0.60):
    """The lower half of a coat: two halves that follow the legs, crossing in front and split at the back."""
    ys = [y for y in (0.855, 0.735, 0.62, 0.50, 0.40) if y > hem + 0.04] + [hem]
    for x in (-1, 1):

        def weigh(p, x=x):
            own = 0.80 + 0.20 * smooth(p.x * x / 0.09)
            return drape(p, 0.745, 0.24, own if x > 0 else 1 - own, 0.25)

        angles = ([-17] if x > 0 else [4]) + [22, 45, 68, 90, 112, 135, 158, 180]
        grid = []
        for y in ys:
            row = []
            for i, a in enumerate(angles):
                spot = m.spot(a * x, y, 0.010 + (0.010 if x > 0 and i < 2 else 0.0))
                if a == 180:
                    spot.normal = Vector((0, 0, 1))
                    spot.point.x = x * (0.001 + 0.075 * max(0.0, split - y))
                row.append(spot)
            grid.append(row)
        m.cloth(grid, color, shade(color, -0.45), weigh)


def apron(m, color, string, hem=0.36, top=1.165, waist=0.857, dirt=None):
    def weigh(p):
        out = drape(p, 0.755, 0.22, smooth((p.x + 0.065) / 0.13), 0.65)
        return {"chest": 1.0} if p.y > 0.93 else {"chest": 0.5, "hips": 0.5} if p.y > 0.90 else out

    # height, how far around the body it reaches, distance from it
    rows = [(top, 27, 0.014), (1.09, 34, 0.018), (1.02, 45, 0.022), (0.96, 60, 0.024), (0.91, 76, 0.022),
            (waist, 82, 0.014), (0.745, 80, 0.020), (0.64, 78, 0.022), (0.54, 76, 0.024), (0.45, 75, 0.026),
            (hem, 74, 0.028)]
    grid = [[m.spot(reach * k / 5, y, out) for k in range(-5, 6)] for y, reach, out in rows]
    m.cloth(grid, color, shade(color, -0.3), weigh, thick=0.014)
    for x in (-1, 1):
        m.lay([m.front(0.070 * x, top - 0.02, 0.022), m.front(0.080 * x, 1.20, 0.014),
               Spot((0.092 * x, 1.262, -0.080), (0, 1, -0.7)), Spot((0.088 * x, 1.290, 0.030), (0, 1, 0.2)),
               Spot((0.030 * x, 1.270, 0.126), (0, 0.6, 1))], 0.026, string)
    if dirt:
        for x, y, size in ((-0.09, 0.42, 0.09), (0.11, 0.47, 0.06)):
            with m.at(m.front(x, y, 0.030), weigh(Vector((x, y, 0)))):
                stain(m, size, dirt)


def bow(m, color):
    """The knot of an apron string, hanging down."""
    m.box((0, 0, -0.012), (0.030, 0.032, 0.024), color, ANY, bevel=0.008)
    for x in (-1, 1):
        m.box((0.036 * x, 0.010, -0.010), (0.052, 0.030, 0.016), shade(color, 0.05), ANY, (0, 0, 14 * x), bevel=0.007)
        m.box((0.026 * x, -0.062, -0.008), (0.022, 0.110, 0.010), shade(color, -0.04), ANY, (0, 0, 17 * x))


def stain(m, size, color):
    """A thin uneven splash."""
    ring = []
    for i in range(9):
        k = size * m.rng.uniform(0.32, 0.58)
        ring.append((k * 1.25 * math.cos(math.tau * i / 9), k * math.sin(math.tau * i / 9)))
    m.loft([[(px, py, z) for px, py in ring] for z in (0.015, -0.002)], color, ANY, jitter=0.02)


def arm(m, side, color, rolled=False, skin=SKIN, glove=None, gauntlet=False, slim=1.0, cuff=None, tab=True):
    x = 1 if side == "r" else -1
    c = 0.225 * x
    up, low = "arm_" + side, "forearm_" + side
    elbow = {up: 0.5, low: 0.5}
    rows = [(1.262, 0.035, 0.040, up), (1.245, 0.066, 0.070, up), (1.195, 0.083, 0.086, up), (1.090, 0.079, 0.082, up)]
    bare = [(1.010, 0.054, 0.058, up), (0.955, 0.055, 0.060, elbow), (0.895, 0.058, 0.062, low),
            (0.800, 0.047, 0.050, low), (0.715, 0.036, 0.041, low)]
    if rolled:
        rows += [(1.020, 0.078, 0.081, up), (0.990, 0.070, 0.074, up)]
        m.loft([oval(y, a * slim, b * slim, c, 0, 10) for y, a, b, _ in bare], skin, [r[3] for r in bare], jitter=0.03)
        for y, r in ((1.036, 0.086), (1.012, 0.089)):  # two turns of the sleeve
            m.loft([oval(y - dy, (r + dr) * (1 + slim) / 2, (r + dr) * (1 + slim) / 2, c, 0, 10) for dy,
                    dr in ((-0.012, -0.004), (0.006, 0.0), (0.028, -0.003))], shade(color, 0.09), up,
                   bottom=shade(color, -0.4))
    else:
        rows += [(1.000, 0.074, 0.078, up), (0.955, 0.073, 0.077, elbow), (0.910, 0.072, 0.075, low),
                 (0.830, 0.071, 0.073, low), (0.760, 0.070, 0.072, low)]
        m.loft([oval(y, a, a + 0.002, c, 0, 10) for y, a in ((0.795, 0.080), (0.722, 0.077))],
               cuff or shade(color, 0.07), low, bottom=shade(color, -0.5))
    m.loft([oval(y, a, b, c - 0.012 * x * (y > 1.24), 0, 10) for y, a, b, _ in rows], color, [r[3] for r in rows])
    if gauntlet:
        m.loft([oval(y, a, a + 0.003, c, 0, 10) for y,
                a in ((0.905, 0.076), (0.880, 0.075), (0.775, 0.052), (0.712, 0.044))],
               [shade(glove, 0.10), glove, glove], low, bottom=shade(glove, -0.3))
    palm(m, side, glove or skin)
    if tab:
        shoulder_tab(m, x, color)


def armband(m):
    """White, on the left sleeve, with a red heart on the outside."""
    c = -0.225
    m.loft([oval(y, a, a + 0.003, c, 0, 10) for y, a in ((1.160, 0.088), (1.052, 0.086))], WHITE, "arm_l", jitter=0.02)
    half = [(0, 0.022), (0.012, 0.036), (0.027, 0.037), (0.037, 0.022), (0.034, 0.004), (0.018, -0.018), (0, -0.038)]
    outline = half + [(-px, py) for px, py in reversed(half[1:-1])]
    for way, r in (((-1, 0, 0), 0.085), ((-0.05, 0, -1), 0.088), ((-0.05, 0, 1), 0.088)):
        n = Vector(way).normalized()
        with m.at(Spot(Vector((c, 1.107, 0)) + n * r, n), "arm_l"):
            m.loft([[(px, py, z) for px, py in outline] for z in (0.004, -0.007)], RED, ANY, jitter=0.02)


def leg(m, side, color, style, leather=BOOT, sole=SOLE, slim=1.0, cargo=False):
    """style: gaiters, boots (tall ones), laced or cuffs (trousers rolled up over low boots)."""
    s = 1 if side == "r" else -1
    x = 0.115 * s
    up, low = "thigh_" + side, "shin_" + side
    rows = [(0.775, 0.080, 0.128, up), (0.730, 0.098, 0.142, up), (0.660, 0.104, 0.136, up), (0.520, 0.096, 0.112, up),
            (0.430, 0.094, 0.106, up), (0.380, 0.099, 0.112, {up: 0.5, low: 0.5})]
    if style == "cuffs":
        rows += [(0.300, 0.091, 0.103, low), (0.160, 0.086, 0.098, low)]
        m.loft([oval(y, a, a + 0.010, x, 0, 10) for y, a in ((0.186, 0.092), (0.176, 0.096), (0.124, 0.094))],
               shade(color, 0.14), low, bottom=shade(color, -0.5))
        m.loft([oval(y, a, b, x, 0.01, 8) for y, a, b in ((0.170, 0.058, 0.070), (0.085, 0.058, 0.076))], leather, low)
    else:
        rows += [(0.332, 0.107, 0.121, low), (0.292, 0.076, 0.084, low)]
        shaft = [(0.318, 0.076, 0.084), (0.300, 0.077, 0.085), (0.215, 0.066, 0.076), (0.170, 0.064, 0.074),
                 (0.150, 0.068, 0.080), (0.090, 0.062, 0.084)]
        if style == "gaiters":
            m.loft([oval(y, a, b, x, 0.004, 10) for y, a,
                    b in ((0.316, 0.077, 0.084), (0.200, 0.066, 0.074), (0.130, 0.068, 0.080), (0.086, 0.076, 0.096))],
                   [shade(GAITER, -0.03), GAITER, shade(GAITER, 0.06)], low, bottom=shade(GAITER, -0.4))
            for i in range(4):
                m.box((x + (0.072 - (0.004 if i else 0)) * s, 0.276 - i * 0.046, -0.020), (0.014, 0.018, 0.034),
                      LEATHER, low)
        else:
            m.loft([oval(y, a, b, x, 0.004, 10) for y, a, b in shaft], leather, low, jitter=0.08)
        if style == "laced":
            for i in range(5):
                y = 0.288 - i * 0.036
                m.box((x, y, -0.082 + i * 0.0015), (0.052, 0.008, 0.012), sole, low, (0, 0, 24 if i % 2 else -24))
    m.loft([oval(y, a * slim, b * slim, x, 0, 10) for y, a, b, _ in rows], color, [r[3] for r in rows], jitter=0.06)
    if cargo:
        m.box((x + 0.096 * s * slim, 0.530, 0.010), (0.024, 0.120, 0.105), shade(color, -0.04), up, (0, 0, 2 * s))
        m.box((x + 0.099 * s * slim, 0.580, 0.010), (0.028, 0.036, 0.113), shade(color, 0.07), up, (0, 0, 2 * s))
    boot(m, side, leather, sole)


# --- gear, facing -z with its back at the origin ------------------------------------------------------------


def suspenders(m, color, buckle, x=0.112, width=0.034, out=0.008, low=0.885):
    for s in (-1, 1):
        m.lay([m.front(x * s, low, out), m.front(x * s * 1.03, 1.06, out), m.front(x * s * 1.06, 1.18, out),
               Spot((x * s * 1.12, 1.264, -0.075), (0, 1, -0.5)), Spot((x * s * 1.10, 1.272, 0.040), (0, 1, 0.3)),
               m.back(x * s, 1.17, out), m.back(x * s * 0.6, 1.00, out), m.back(x * s * 0.8, low, out)], width, color,
              thick=0.008)
        with m.at(m.front(x * s, 0.935, out + 0.006), "chest"):
            m.box((0, 0, -0.004), (width + 0.010, 0.032, 0.010), buckle, ANY)
            m.box((0, 0, -0.008), (width - 0.010, 0.014, 0.006), color, ANY)


def pouch(m, color, stud, w=0.074, h=0.088, d=0.056):
    m.box((0, 0, -d / 2), (w, h, d), color, ANY, bevel=0.008)
    m.box((0, h * 0.27, -d - 0.004), (w + 0.007, h * 0.50, 0.016), shade(color, 0.10), ANY, bevel=0.007)
    m.tube([(0, h * 0.10, -d - 0.010), (0, h * 0.10, -d - 0.018)], 0.008, stud, ANY, 6)


def pouches(m, places, color, stud, **size):
    for angle in places:
        with m.at(m.spot(angle, 0.852, 0.008), "hips", upright=True):
            pouch(m, color, stud, **size)


def bag(m, w, h, d, color, strap, metal, straps=(0,), sides=False):
    m.box((0, 0, -d / 2), (w, h, d), color, ANY, (0, 0, 0), (0.95, 0.94), bevel=0.016)
    m.box((0, h * 0.27, -d - 0.002), (w + 0.010, h * 0.48, 0.026), shade(color, 0.08), ANY, (-4, 0, 0), bevel=0.014)
    m.box((0, h * 0.50, -d / 2), (w + 0.004, 0.024, d + 0.014), shade(color, 0.10), ANY)
    for x in straps:
        m.box((x * w, h * 0.14, -d - 0.020), (0.022, h * 0.66, 0.008), strap, ANY, (-3, 0, 0))
        m.box((x * w, -h * 0.04, -d - 0.024), (0.034, 0.030, 0.008), metal, ANY)
    if sides:
        for x in (-1, 1):
            m.box((x * (w / 2 + 0.018), -h * 0.12, -d * 0.45), (0.042, h * 0.52, d * 0.7), shade(color, -0.05), ANY,
                  bevel=0.010)
            m.box((x * (w / 2 + 0.020), h * 0.08, -d * 0.45), (0.048, h * 0.16, d * 0.78), shade(color, 0.07), ANY)


def bedroll(m, color, strap, half=0.190, r=0.064):
    p = Vector((0, 0, -r))
    for k, grow, look in ((1.0, 0.0, shade(color, 0.05)), (0.70, 0.004, shade(color, -0.35)),
                          (0.50, 0.008, shade(color, 0.05)), (0.24, 0.012, shade(color, -0.35))):
        m.tube([p - Vector((half + grow, 0, 0)), p + Vector((half + grow, 0, 0))], r * k, look, ANY, 9 if k == 1.0
               else 7)
    for x in (-0.085, 0.085):
        m.tube([p + Vector((x - 0.013, 0, 0)), p + Vector((x + 0.013, 0, 0))], r + 0.006, strap, ANY, 9)


def bandolier(m, x, out, pack):
    """A machine-gun belt from the shoulder on the side of x to the other side of the waist and back.
    pack: half width and lowest height of what covers it behind."""

    def line(look, x0, y0, x1, y1, n):
        return [look(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, out) for i in range(n + 1)]

    path = line(m.front, 0.128 * x, 1.200, -0.150 * x, 0.950, 6)
    path += [m.spot(-a * x, 0.930, out) for a in (70, 90, 110)]
    path += line(m.back, -0.150 * x, 0.950, 0.128 * x, 1.200, 5)
    path += [Spot((0.136 * x, 1.262 + out * 0.6, 0.060), (0, 1, 0.5)),
             Spot((0.138 * x, 1.274 + out * 0.6, -0.020), (0, 1, 0)),
             Spot((0.136 * x, 1.252 + out * 0.6, -0.090), (0, 1, -0.8))]
    path.append(path[0])
    lengths = [(b.point - a.point).length for a, b in zip(path, path[1:])]
    count = round(sum(lengths) / 0.0365)
    for i in range(count):
        want, j = sum(lengths) * i / count, 0
        while want > lengths[j]:
            want -= lengths[j]
            j += 1
        k = want / lengths[j]
        a, b = path[j], path[j + 1]
        p, n = a.point.lerp(b.point, k), a.normal.lerp(b.normal, k).normalized()
        if p.z > 0 and abs(p.x) < pack[0] and pack[1] < p.y < 1.20:
            continue
        way = (b.point - a.point).normalized()
        side = way.cross(n).normalized()
        n = side.cross(way)
        rings = []
        for s, r in ((-0.036, 0.0130), (-0.014, 0.0162), (0.014, 0.0162), (0.036, 0.0100)):
            rings.append([p + side * s + way * r - n * 0.004, p + side * s + n * r * 1.25, p
                          + side * s - way * r - n * 0.004])
        m.loft(rings, [BRASS, BLACK, BRASS], "chest", jitter=0.08)


def binoculars(m):
    for x in (-1, 1):
        m.tube([(0.034 * x, 0.056, -0.030), (0.034 * x, 0.034, -0.031), (0.036 * x, 0.030, -0.032),
                (0.040 * x, -0.052, -0.040)], [0.018, 0.018, 0.026, 0.031], BLACK, ANY, 8)
        m.tube([(0.040 * x, -0.050, -0.040), (0.040 * x, -0.058, -0.041)], 0.024, shade(GLASS, -0.3), ANY, 8)
        m.box((0.034 * x, 0.022, -0.032), (0.052, 0.012, 0.054), STEEL, ANY)
    m.box((0, 0.000, -0.034), (0.040, 0.050, 0.024), GUNMETAL, ANY)
    m.box((0, 0.024, -0.040), (0.018, 0.030, 0.020), STEEL, ANY)


def hang_binoculars(m, strap, y=0.985):
    with m.at(m.front(0, y, 0.010), "chest", upright=True):
        binoculars(m)
    for x in (-1, 1):
        m.lay([m.front(0.040 * x, y + 0.030, 0.014), m.front(0.066 * x, 1.12, 0.020), m.front(0.082 * x, 1.20, 0.022)],
              0.012, strap)


def ladle(m, handle):
    m.box((0, -0.030, -0.014), (0.022, 0.120, 0.016), handle, ANY)
    m.tube([(0, -0.080, -0.014), (0, -0.300, -0.020)], 0.008, STEEL, ANY, 6)
    cup = [(-0.352, 0.022), (-0.336, 0.044), (-0.300, 0.056)]
    m.loft([oval(y, r, r, 0, -0.064, 10) for y, r in cup], [shade(STEEL, -0.05), shade(STEEL, 0.15)], ANY)
    m.loft([oval(y, 0.047, 0.047, 0, -0.064, 10) for y in (-0.304, -0.298)], shade(STEEL, -0.45), ANY)


def wrench(m, long=0.24, width=1.0):
    metal = shade(STEEL, 0.22)
    m.box((0, 0, -0.010), (0.024 * width, long, 0.012), metal, ANY)
    m.box((0, 0, -0.016), (0.010 * width, long * 0.7, 0.006), shade(metal, -0.25), ANY)
    jaw = [(-0.018, 0), (-0.036, 0.022), (-0.034, 0.056), (-0.014, 0.070), (-0.012, 0.034), (0.012, 0.030),
           (0.018, 0.066), (0.036, 0.050), (0.034, 0.018), (0.016, -0.004)]
    # two convex halves and a bridge, because the gap must stay open
    for part in ([0, 1, 2, 3, 4], [5, 6, 7, 8, 9], [0, 4, 5, 9]):
        m.loft([[(jaw[i][0] * width, long / 2 - 0.006 + jaw[i][1] * width, z * (0.9 if len(part) == 4 else 1))
                 for i in part] for z in (-0.002, -0.020)], metal, ANY, jitter=0.02)
    m.tube([(0, -long / 2, -0.002), (0, -long / 2, -0.018)], 0.020 * width, metal, ANY, 8)
    m.tube([(0, -long / 2, -0.010), (0, -long / 2, -0.021)], 0.009 * width, GUNMETAL, ANY, 6)


def pliers(m, long=0.20, grip=GUNMETAL):
    """Jaws up, handles down."""
    m.tube([(0, 0, -0.004), (0, 0, -0.024)], 0.018, STEEL, ANY, 8)
    for x in (-1, 1):
        m.loft([[(0.002 * x, 0, z), (0.024 * x, 0.006, z), (0.024 * x, 0.040, z), (0.006 * x, 0.066, z)]
                for z in (-0.006, -0.022)], STEEL, ANY)
        m.tube([(0.006 * x, -0.004, -0.014), (0.026 * x, -long * 0.35, -0.014), (0.026 * x, -long, -0.014)],
               [0.008, 0.009, 0.010], grip, ANY, 6)


def rag(m, color):
    for x, long, look in ((-0.026, 0.170, 0.02), (0.002, 0.205, 0.10), (0.028, 0.150, -0.06)):
        m.loft([[(x - 0.017, y, z), (x, y, z - 0.014), (x + 0.017, y, z), (x, y, 0.004)] for y,
                z in ((0.010, -0.016), (-0.040, -0.022), (-long, -0.012))], shade(color, look), ANY)


def frame(m, wood, y0=0.72, y1=1.34):
    """A wooden carrying frame on the back; returns the spot where the load stands."""
    z = 0.196
    for x in (-1, 1):
        m.box((0.150 * x, (y0 + y1) / 2, z), (0.036, y1 - y0, 0.030), wood, "chest")
        m.ribbon([(0.135 * x, 1.195, z - 0.01), (0.128 * x, 1.272, 0.060), (0.126 * x, 1.268, -0.060),
                  (0.134 * x, 1.19, -0.168), (0.150 * x, 1.05, -0.166)],
                 [(0, 1, 1), (0, 1, 0.4), (0, 1, -0.5), (0, 0.4, -1), (0, 0, -1)], 0.040, 0.008, LEATHER, "chest")
        m.lay([m.front(0.150 * x, 1.06, 0.010), m.spot(68 * x, 0.955, 0.010), m.spot(100 * x, 0.92, 0.010),
               Spot((0.165 * x, 0.90, z - 0.01), (x, 0, 0.5))], 0.030, LEATHER)
        for y in (0.790, 1.240):
            m.tube([(0.150 * x, y, z + 0.030), (0.150 * x, y, z + 0.044)], 0.010, STEEL, "chest", 6)
    for y in (0.790, 1.240):
        m.box((0, y, z + 0.022), (0.366, 0.040, 0.022), shade(wood, 0.05), "chest")
    return Spot((0, 0, z + 0.030), (0, 0, 1))


def parcel(m):
    m.box((0, 0, -0.050), (0.236, 0.200, 0.110), rgb("b8935c"), ANY)
    m.box((0, 0.004, -0.106), (0.200, 0.110, 0.006), rgb("c7a46d"), ANY)
    for size in ((0.242, 0.012, 0.118), (0.012, 0.206, 0.118)):
        m.box((0, 0, -0.050), size, rgb("7d6237"), ANY)
    m.box((0, 0, -0.112), (0.030, 0.024, 0.014), rgb("7d6237"), ANY, (0, 0, 40))


def jerrycan(m):
    tin = shade(STEEL, 0.14)
    outline = [(-0.105, -0.150), (0.105, -0.150), (0.115, -0.138), (0.115, 0.100), (0.070, 0.150), (-0.100, 0.150),
               (-0.115, 0.135), (-0.115, -0.138)]
    m.loft([[(px * k, py * k, z) for px, py in outline] for z,
            k in ((0.0, 0.94), (-0.014, 1.0), (-0.100, 1.0), (-0.114, 0.92))], tin, ANY)
    for turn in (37, -37):
        m.box((0, -0.010, -0.114), (0.200, 0.016, 0.012), shade(tin, -0.22), ANY, (0, 0, turn))
    m.box((0, -0.010, -0.117), (0.066, 0.066, 0.014), shade(tin, 0.10), ANY, bevel=0.008)
    m.tube([(-0.075, 0.145, -0.057), (-0.070, 0.184, -0.057), (0.030, 0.184, -0.057), (0.040, 0.145, -0.057)], 0.010,
           tin, ANY, 6)
    m.tube([(0.088, 0.125, -0.057), (0.112, 0.158, -0.057)], 0.022, GUNMETAL, ANY, 8)


def clipboard(m):
    m.box((0, 0, -0.008), (0.135, 0.200, 0.010), WOOD, ANY)
    m.box((0, -0.010, -0.015), (0.108, 0.158, 0.006), rgb("efe6cf"), ANY, jitter=0.01)
    for y in (0.030, 0.004, -0.022, -0.048):
        m.box((-0.006, y, -0.0185), (0.076, 0.005, 0.002), rgb("a69c86"), ANY)
    m.box((0, 0.088, -0.018), (0.070, 0.022, 0.014), STEEL, ANY)
    m.tube([(0, 0.106, -0.004), (0, 0.106, -0.018)], 0.014, STEEL, ANY, 8)


def cable(m, color=GUNMETAL):
    """A coil of cable."""
    for r, z in ((0.088, -0.016), (0.071, -0.024)):
        ring = [math.tau * i / 12 + 0.26 for i in range(13)]
        m.tube([(r * math.cos(a), r * 1.18 * math.sin(a), z) for a in ring], 0.012,
               shade(color, 0.08 if r > 0.08 else -0.12), ANY, 4)
    for x, y, w, h in ((0, 0.092, 0.024, 0.050), (0.080, 0, 0.050, 0.024), (-0.080, 0, 0.050, 0.024),
                       (0, -0.092, 0.024, 0.050)):
        m.box((x, y, -0.020), (w, h, 0.040), WEBBING, ANY)


def spade(m, wood=WOOD):
    """A short shovel, blade down."""
    m.tube([(0, 0.150, -0.016), (0, -0.150, -0.016)], 0.011, wood, ANY, 6)
    for x in (-1, 1):
        m.tube([(0, 0.148, -0.016), (0.030 * x, 0.176, -0.016), (0.030 * x, 0.206, -0.016)], 0.007, GUNMETAL, ANY, 5)
    m.tube([(-0.036, 0.206, -0.016), (0.036, 0.206, -0.016)], 0.010, wood, ANY, 6)
    m.tube([(0, -0.110, -0.016), (0, -0.190, -0.018)], 0.015, GUNMETAL, ANY, 6)
    blade = [(-0.052, -0.170), (0.052, -0.170), (0.056, -0.260), (0, -0.325), (-0.056, -0.260)]
    m.loft([[(px, py, z - abs(px) * 0.15) for px, py in blade] for z in (-0.010, -0.020)], STEEL, ANY)


def tool_handle(m, long=0.26, wood=WOOD):
    m.tube([(0, 0.02, -0.014), (0, -long, -0.014)], [0.012, 0.015], wood, ANY, 6)


def screwdriver(m, wood):
    m.tube([(0, 0.075, -0.014), (0, 0.060, -0.014), (0, 0.010, -0.014)], [0.010, 0.015, 0.011], wood, ANY, 6)
    m.tube([(0, 0.010, -0.014), (0, -0.110, -0.014)], 0.005, STEEL, ANY, 5)


def ammo_box(m):
    tin = rgb("6c6f66")
    m.box((0, 0, -0.056), (0.170, 0.130, 0.110), tin, ANY)
    m.box((0, 0.070, -0.056), (0.182, 0.022, 0.122), shade(tin, 0.10), ANY)
    for y in (0.020, -0.006, -0.032):
        m.box((0.012, y, -0.112), (0.110, 0.010, 0.008), shade(tin, -0.25), ANY)
    m.box((-0.064, 0.040, -0.116), (0.026, 0.052, 0.012), STEEL, ANY)
    m.tube([(-0.050, 0.078, -0.056), (-0.040, 0.100, -0.056), (0.040, 0.100, -0.056), (0.050, 0.078, -0.056)], 0.007,
           GUNMETAL, ANY, 5)


def canister(m):
    """The ribbed tin of a gas mask, lying on its side."""
    tin = shade(STEEL, 0.10)
    m.tube([(-0.130, 0, -0.066), (0.100, 0, -0.066)], 0.062, tin, ANY, 12)
    m.tube([(-0.144, 0, -0.066), (-0.112, 0, -0.066)], 0.068, shade(tin, -0.08), ANY, 12)
    m.tube([(0.074, 0, -0.066), (0.092, 0, -0.066)], 0.068, shade(tin, -0.12), ANY, 12)
    m.tube([(0.092, 0, -0.066), (0.142, 0, -0.066)], [0.070, 0.066], shade(tin, 0.10), ANY, 12)
    for i in range(7):
        a = math.radians(-60 + i * 40)
        m.box((-0.018, math.sin(a) * 0.062, -0.066 - math.cos(a) * 0.062), (0.150, 0.010, 0.010), shade(tin, -0.30),
              ANY, (math.degrees(a), 0, 0))
    m.box((0.096, 0.030, -0.128), (0.024, 0.040, 0.012), STEEL, ANY, (-20, 0, 0))


def canteen(m, color, strap):
    can = [(-0.075, 0.034, 0.028), (-0.055, 0.056, 0.038), (0.035, 0.056, 0.038), (0.065, 0.036, 0.028)]
    m.loft([oval(y, a, b, 0, -0.040, 8) for y, a, b in can], color, ANY)
    m.loft([oval(y, 0.019, 0.019, 0, -0.040, 8) for y in (0.060, 0.096)], GUNMETAL, ANY)
    m.box((0, 0.000, -0.076), (0.018, 0.120, 0.008), strap, ANY)


# --- people -----------------------------------------------------------------------------------------------


def legs(m, color, style, leather=BOOT, sole=SOLE, **kw):
    for side in ("l", "r"):
        leg(m, side, color, style, leather, sole, **kw)


def arms(m, color, **kw):
    for side in ("l", "r"):
        arm(m, side, color, **kw)


def dirty(m, places, color, bone="chest"):
    for spot, size in places:
        with m.at(spot, bone):
            stain(m, size, color)


def sleeve_spot(side, y, way, r):
    x = 0.225 if side == "r" else -0.225
    n = Vector(way).normalized()
    return Spot(Vector((x, y, 0)) + n * r, n)


def leg_spot(side, y, way, r):
    x = 0.115 if side == "r" else -0.115
    n = Vector(way).normalized()
    return Spot(Vector((x, y, 0)) + n * r, n)


def machine_gunner():
    m = Body(11, shape(TORSO, 1.04))
    legs(m, TROUSER, "gaiters", cargo=True)
    trunk(m, WOOL)
    seam(m, 0, 0.64, 1.12, WOOL)
    buttons(m, (0,), (0.96, 0.915), LEATHER)
    lapels(m, WOOL, shade(WOOL, -0.18))
    for x in (-1, 1):
        pocket(m, 0.115 * x, 0.715, WOOL, LEATHER, bone="hips", box=False)
    belt(m, LEATHER, BRASS)
    pouches(m, (-68, -34, 34, 68), CANVAS, LEATHER, w=0.092, h=0.112, d=0.060)
    bandolier(m, 1, 0.012, (0.170, 1.110))
    bandolier(m, -1, 0.032, (0.170, 1.110))
    with m.at(m.back(0, 1.165, 0.030), "chest", upright=True):
        bedroll(m, CANVAS, LEATHER, 0.175, 0.066)
    arms(m, WOOL)
    face(m, brow=(9, 0.028, 0.0), mouth=None, nose_size=(1.1, 1.0))
    beard(m)
    moustache(m, "classic", shade(HAIR, 0.05))
    pot_helmet(m, chin=False)
    return m


def engineer():
    m = Body(12)
    legs(m, TROUSER, "gaiters", cargo=True)
    trunk(m, WOOL)
    seam(m, 0, 0.64, 1.12, WOOL)
    buttons(m, (0,), (1.07, 0.985, 0.915), LEATHER)
    lapels(m, WOOL, shade(WOOL, -0.18))
    for x in (-1, 1):
        pocket(m, 0.070 * x, 1.050, WOOL, LEATHER, (0.080, 0.105))
        pocket(m, 0.125 * x, 0.715, WOOL, LEATHER, bone="hips", box=False)
    suspenders(m, WEBBING, STEEL, 0.128)
    belt(m, WEBBING, STEEL)
    pouches(m, (-56, -30, 30, 56), CANVAS, LEATHER, w=0.068, h=0.080, d=0.046)
    # pliers in a sheath on the right, more tools on the left
    with m.at(m.spot(84, 0.790, 0.020), sway(1), upright=True):
        pliers(m, 0.10, GUNMETAL)
        m.box((0, -0.070, -0.016), (0.062, 0.150, 0.040), LEATHER, ANY, (0, 0, 0), (1.15, 1.1), bevel=0.010)
        m.box((0, -0.012, -0.020), (0.074, 0.022, 0.048), shade(LEATHER, 0.12), ANY)
    with m.at(m.spot(-66, 0.755, 0.040), sway(-1), upright=True):
        pliers(m, 0.170, GUNMETAL)
    with m.at(m.spot(-94, 0.800, 0.020), sway(-1), upright=True):
        tool_handle(m, 0.250)
        m.box((0, 0.045, -0.014), (0.034, 0.080, 0.024), GUNMETAL, ANY)
        m.box((0.014, 0.090, -0.014), (0.056, 0.026, 0.026), STEEL, ANY)
        m.box((0, -0.020, -0.016), (0.044, 0.030, 0.034), LEATHER, ANY)
    with m.at(m.back(-0.088, 1.060, 0.014), "chest", upright=True):
        cable(m)
    with m.at(m.back(0.092, 1.050, 0.014), "chest", roll=0, upright=True):
        spade(m)
        m.box((0, 0.090, -0.016), (0.044, 0.028, 0.034), WEBBING, ANY)
        m.box((0, -0.070, -0.016), (0.044, 0.028, 0.034), WEBBING, ANY)
    with m.at(m.back(-0.070, 0.820, 0.012), "hips", upright=True):
        pouch(m, CANVAS, LEATHER, w=0.090)
    arms(m, WOOL, rolled=True, glove=GLOVE, gauntlet=True)
    face(m, brow=(-4, 0.024, 0.0), mouth="smile")
    pot_helmet(m)
    m.loft([hat_ring(0.190, 0.204, y, 0.006, 0.10) for y in (1.592, 1.622)], WEBBING, "head")
    goggles(m, 1.636, -0.204, rgb("7a6546"), 14)
    return m


def medic():
    m = Body(13)
    legs(m, TROUSER, "gaiters", cargo=True)
    trunk(m, WOOL)
    seam(m, 0, 0.64, 1.12, WOOL)
    buttons(m, (0,), (1.00, 0.920, 0.780), LEATHER)
    lapels(m, WOOL, shade(WOOL, -0.18))
    for x in (-1, 1):
        pocket(m, 0.080 * x, 1.075, WOOL, LEATHER, (0.090, 0.090))
    suspenders(m, WEBBING, STEEL, 0.132)
    belt(m, WEBBING, STEEL)
    pack = shade(CANVAS, 0.16)
    medic_bags(m, pack, shade(CANVAS, 0.22), LEATHER, BRASS)
    arms(m, WOOL)
    armband(m)
    face(m, brow=(-10, 0.022, 0.010), mouth="smile")
    glasses(m)
    pot_helmet(m)
    return m


def medic_bags(m, color, strap, leather, metal):
    for x in (-1, 1):
        spots = [Spot((0.092 * x, 1.262, -0.068), (0, 1, -0.6)), m.front(0.088 * x, 1.200, 0.024)]
        for i in range(1, 7):
            spots.append(m.front((0.088 - 0.046 * i) * x, 1.200 - 0.062 * i, 0.016 + (0.010 if x > 0 else 0)))
        spots.append(Spot((-0.232 * x, 0.790, -0.120), (-x, 0.2, -1)))
        m.lay(spots, 0.034, strap)
        m.lay([m.back(0.09 * x, 1.17, 0.012), m.back(0, 0.99, 0.012), m.back(-0.130 * x, 0.88, 0.016),
               Spot((-0.236 * x, 0.790, 0.055), (-x, 0.2, 1))], 0.034, strap)
        with m.at(Spot((0.222 * x, 0.690, -0.035), (x, 0.12, -0.22)), sway(x)):
            bag(m, 0.180, 0.200, 0.078, color, leather, metal)
    with m.at(m.back(0, 1.065, 0.010), "chest", upright=True):
        bag(m, 0.230, 0.250, 0.100, color, leather, metal, (-0.24, 0.24), sides=True)


def officer():
    m = Body(14, coat_rows(0.540, a=0.256, b=0.204))
    legs(m, TROUSER, "boots", BOOT)
    trunk(m, WOOL, until=0.735)
    skirt(m, WOOL, 0.540, 0.70)
    lapels(m, WOOL, shade(CANVAS, 0.05), 0.15, 0.130, tie=shade(WOOL, -0.35), flaps=False)
    big_collar(m, shade(WOOL, 0.07))
    seam(m, 0.062, 0.89, 1.10, WOOL)
    buttons(m, (-0.055, 0.055), (0.905, 0.760), LEATHER, 0.013, 0.020)
    for x in (-1, 1):
        with m.at(m.front(0.150 * x, 0.760, 0.012), "hips"):
            m.box((0, 0, -0.006), (0.096, 0.036, 0.016), shade(WOOL, 0.08), ANY, (0, 0, 6 * x), bevel=0.006)
    belt(m, LEATHER, BRASS)
    band(m, 1.128, 1.136, 0.004, shade(WOOL, -0.12), "chest")
    hang_binoculars(m, LEATHER)
    # the map case on a strap over the right shoulder
    m.lay([Spot((0.120 * 1, 1.268, 0.000), (0, 1, 0)), m.back(0.105, 1.18, 0.012), m.back(0.02, 1.05, 0.012),
           m.back(-0.08, 0.92, 0.012), m.back(-0.165, 0.83, 0.018), Spot((-0.236, 0.775, 0.060), (-1, 0, 0.6))], 0.026,
          LEATHER)
    with m.at(Spot((-0.236, 0.690, -0.030), (-1, 0.12, -0.25)), sway(-1)):
        bag(m, 0.150, 0.180, 0.046, BOOT, shade(BOOT, -0.3), BRASS)
    arms(m, WOOL, cuff=shade(WOOL, 0.08))
    for x in (-1, 1):
        m.box((0.225 * x + 0.078 * x, 0.765, -0.010), (0.012, 0.024, 0.060), LEATHER, "forearm_r" if x > 0
              else "forearm_l")
    face(m, brow=(8, 0.024, 0.0), hair=DARK_HAIR, mouth=None)
    moustache(m, "classic", DARK_HAIR)
    pipe(m)
    officer_cap(m, shade(WOOL, 0.02), shade(WOOL, -0.10), LEATHER, BRASS, rgb("33363a"), WOOL)
    return m


def mechanic():
    m = Body(15, tucked())
    suit = shade(WOOL, -0.05)
    legs(m, suit, "cuffs")
    trunk(m, suit, suit)
    lapels(m, suit, WHITE, 0.13)
    seam(m, 0, 0.89, 1.12, suit)
    buttons(m, (0,), (1.08, 0.99, 0.91), LEATHER)
    for x in (-1, 1):
        pocket(m, 0.098 * x, 1.055, suit, LEATHER)
    belt(m, shade(LEATHER, -0.15), STEEL)
    for a in (-52, 52, -128, 128):
        with m.at(m.spot(a, 0.857, 0.012), "hips"):
            m.box((0, 0, -0.004), (0.018, 0.066, 0.014), shade(suit, 0.08), ANY)
    with m.at(m.front(-0.100, 1.065, 0.026), "chest", roll=-14):
        wrench(m, 0.180)
    with m.at(m.spot(-72, 0.795, 0.006), sway(-1), upright=True):
        rag(m, rgb("b9ab8a"))
    with m.at(m.back(-0.120, 0.760, 0.004), "hips"):
        m.box((0, 0, -0.004), (0.095, 0.100, 0.012), shade(suit, 0.04), ANY)
    with m.at(m.back(0.120, 0.760, 0.004), "hips"):
        m.box((0, 0, -0.004), (0.095, 0.100, 0.012), shade(suit, 0.04), ANY)
    oil = shade(suit, -0.36)
    dirty(m, [(m.front(0.120, 1.165, 0.001), 0.070), (m.back(0.070, 1.110, 0.001), 0.100),
              (m.back(-0.090, 0.980, 0.001), 0.080), (m.front(0.060, 0.930, 0.001), 0.060)], oil)
    for side, y, r in (("r", 0.395, 0.112), ("l", 0.405, 0.111)):
        dirty(m, [(leg_spot(side, y, (0.1, 0, -1), r), 0.085)], oil, {"thigh_" + side: 0.5, "shin_" + side: 0.5})
    dirty(m, [(leg_spot("r", 0.545, (0.35, 0, -1), 0.112), 0.075)], oil, "thigh_r")
    arms(m, suit, rolled=True, tab=False)
    for side, way in (("r", (0.7, 0, -1)), ("l", (-1, 0, -0.5))):
        dirty(m, [(sleeve_spot(side, 0.850, way, 0.0515), 0.036)], rgb("a27356"), "forearm_" + side)
    face(m, brow=(3, 0.025, 0.0), mouth="smile", stubble=0.18, hair=DARK_HAIR)
    dirty(m, [(Spot((-0.092, 1.438, -0.1335), (-0.33, 0, -1)), 0.044)], rgb("94684e"), "head")
    work_cap(m, suit)
    return m


def cook():
    m = Body(16, tucked(1.06, 0.085))
    legs(m, TROUSER, "laced", BOOT)
    trunk(m, WOOL, TROUSER)
    points(m, WOOL)
    m.sheet([(-0.030, 1.262, -0.006), (0.030, 1.262, -0.006), (0, 1.205, -0.006)], shade(SKIN, -0.05))
    m.rows = apron_rows(m.rows, 0.262, 0.236, -0.020)
    apron(m, LINEN, shade(LINEN, 0.05), hem=0.350, dirt=shade(LINEN, -0.16))
    band(m, 0.848, 0.872, 0.018, shade(LINEN, 0.08))
    with m.at(m.front(0, 0.858, 0.022), "hips"):
        bow(m, shade(LINEN, 0.10))
    with m.at(m.back(0, 0.858, 0.018), "hips"):
        bow(m, shade(LINEN, 0.10))
    with m.at(m.spot(-70, 0.855, 0.024), sway(-1), upright=True, roll=-6):
        ladle(m, WOOD)
    arms(m, WOOL, rolled=True, slim=1.08)
    face(m, brow=(-10, 0.026, 0.000), mouth=None, jaw=1.09, cheeks=True, nose_size=(1.35, 1.1), nose_color=BLUSH,
         neck=0.012, hair=rgb("5d3a24"))
    m.loft(
        [
            oval(y, a, b, 0, z, 12, 2.4)
            for y, a, b, z in (
                (1.262, 0.070, 0.055, -0.060),
                (1.292, 0.128, 0.105, -0.030),
                (1.330, 0.120, 0.100, -0.030),
            )
        ],
        shade(SKIN, -0.04),
        "head",
        jitter=0.03,
    )  # a second chin
    m.box((0, 1.352, -0.148), (0.050, 0.010, 0.012), shade(NOSE, -0.3), "head")
    moustache(m, "walrus", rgb("6a4228"))
    chef_hat(m)
    return m


def tanker():
    m = Body(17, tucked())
    legs(m, TROUSER, "boots", BOOT)
    trunk(m, JACKET, TROUSER)
    lapels(m, JACKET, WOOL, 0.150, 0.135, tie=shade(WOOL, -0.12), look=0.10)
    band(m, 0.800, 0.846, 0.016, shade(JACKET, -0.06))
    m.lay([m.front(0.022, y, 0.004) for y in (0.84, 0.95, 1.05, 1.10)], 0.010, STEEL,
          ["hips", "chest", "chest", "chest"], 0.004)
    with m.at(m.front(0.022, 1.092, 0.008), "chest"):
        m.box((0, -0.014, -0.004), (0.014, 0.036, 0.010), shade(STEEL, 0.2), ANY)
    for x in (-1, 1):
        with m.at(m.front(0.120 * x, 0.985, 0.002), "chest"):
            m.box((0, 0, -0.002), (0.016, 0.096, 0.012), shade(JACKET, -0.35), ANY, (0, 0, 24 * x))
        with m.at(m.back(0.105 * x, 0.745, 0.002), "hips"):
            m.box((0, 0, -0.004), (0.088, 0.030, 0.014), shade(TROUSER, 0.08), ANY)
    belt(m, shade(LEATHER, -0.12), STEEL, low=0.838)
    band(m, 1.112, 1.120, 0.004, shade(JACKET, -0.25), "chest")
    arms(m, JACKET, glove=rgb("46322b"), cuff=shade(JACKET, -0.14))
    face(m, brow=(4, 0.024, 0.0), mouth="flat", ears=False)
    tanker_helmet(m)
    return m


def carrier():
    m = Body(18, tucked())
    shirt = rgb("cfc4a4")
    legs(m, TROUSER, "gaiters")
    trunk(m, shirt, TROUSER)
    points(m, shirt)
    m.sheet([(-0.034, 1.262, -0.006), (0.034, 1.262, -0.006), (0, 1.190, -0.006)], shade(SKIN, -0.05))
    seam(m, 0, 0.89, 1.17, shirt)
    buttons(m, (0,), (1.13, 1.06, 0.99, 0.92), STEEL, 0.009)
    for x in (-1, 1):
        pocket(m, 0.078 * x, 1.070, shirt, STEEL, (0.080, 0.090))
    suspenders(m, shade(LEATHER, -0.1), STEEL, 0.095, 0.024)
    belt(m, WEBBING, STEEL)
    load = frame(m, WOOD)
    for turn in (38, -38):
        m.box((0, 1.090, 0.196), (0.330, 0.028, 0.014), shade(WOOD, -0.08), "chest", (0, 0, turn))
    load.point.y = 0.935
    with m.at(load, "chest"):
        parcel(m)
    with m.at(m.spot(-62, 0.745, 0.012), sway(-1), roll=9, upright=True):
        clipboard(m)
    arms(m, shirt, rolled=True)
    face(m, brow=(-5, 0.025, 0.0), mouth="smile", hair=DARK_HAIR)
    side_cap(m, WOOL)
    return m


def field_kit(m, metal=STEEL):
    """What every man of the other army wears: a buttoned tunic, a black belt and straps."""
    points(m, FIELD)
    seam(m, 0, 0.64, 1.18, FIELD)
    belt(m, BLACK, metal, big=True)


def enemy_soldier():
    m = Body(21, coat_rows(0.320))
    legs(m, FIELD_DARK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, FIELD, until=0.735)
    skirt(m, FIELD, 0.320)
    lapels(m, FIELD, shade(FIELD, -0.35), 0.06, 0.125)
    seam(m, 0.078, 0.89, 1.15, FIELD)
    buttons(m, (-0.052, 0.052), (1.110, 1.030, 0.950), STEEL, 0.013)
    buttons(m, (-0.052, 0.052), (0.755,), STEEL, 0.013, 0.020)
    suspenders(m, BLACK, STEEL)
    belt(m, BLACK, STEEL)
    pouches(m, (-60, -34, 34, 60), BLACK, STEEL)
    for x in (-1, 1):
        with m.at(m.front(0.160 * x, 0.735, 0.012), "hips"):
            m.box((0, 0, -0.006), (0.090, 0.044, 0.016), shade(FIELD, 0.08), ANY, (0, 0, 8 * x), bevel=0.006)
    with m.at(m.back(0, 1.135, 0.010), "chest", upright=True):
        bag(m, 0.210, 0.170, 0.076, CLOTH, BLACK, STEEL, (-0.24, 0.24))
    with m.at(m.back(0, 0.950, 0.014), "chest", roll=-9, upright=True):
        canister(m)
    with m.at(m.back(0.135, 0.750, 0.020), sway(1), upright=True):
        bag(m, 0.135, 0.150, 0.055, CLOTH, BLACK, STEEL)
    with m.at(m.back(-0.135, 0.750, 0.020), sway(-1), upright=True):
        canteen(m, shade(CLOTH, -0.06), BLACK)
    arms(m, FIELD)
    face(m, brow=(15, 0.025, -0.002), stern=True, mouth="frown", hair=DARK_HAIR)
    moustache(m, "handlebar", rgb("4a3222"))
    monocle(m)
    flared_helmet(m)
    return m


def enemy_machine_gunner():
    m = Body(22, shape(TORSO, 1.05))
    legs(m, FIELD_DARK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, FIELD)
    field_kit(m)
    buttons(m, (0,), (0.96, 0.915, 1.20), STEEL)
    for x in (-1, 1):
        pocket(m, 0.115 * x, 0.705, FIELD, STEEL, bone="hips", box=x < 0)
    pouches(m, (-60, -35), BLACK, STEEL, h=0.100)
    with m.at(m.spot(47, 0.800, 0.024), sway(1), upright=True):
        ammo_box(m)
    with m.at(m.spot(-98, 0.760, 0.010), sway(-1), upright=True):
        canteen(m, CLOTH, BLACK)
    bandolier(m, 1, 0.012, (0.110, 1.000))
    bandolier(m, -1, 0.032, (0.110, 1.000))
    with m.at(m.back(0, 1.090, 0.030), "chest", upright=True):
        bag(m, 0.230, 0.200, 0.085, CLOTH, BLACK, STEEL, (-0.24, 0.24))
    with m.at(m.back(-0.120, 0.760, 0.012), "hips", upright=True):
        bag(m, 0.140, 0.130, 0.052, CLOTH, BLACK, STEEL)
    with m.at(m.back(0.115, 0.775, 0.012), "hips", upright=True):
        bag(m, 0.115, 0.110, 0.048, CLOTH, BLACK, STEEL)
    arms(m, FIELD)
    face(m, brow=(18, 0.032, -0.004), stern=True, mouth="frown", jaw=1.10, stubble=0.32, neck=0.018,
         nose_size=(1.2, 1.0), hair=DARK_HAIR)
    flared_helmet(m, chin=False)
    return m


def enemy_engineer():
    m = Body(23, [(0.340, 0.250, 0.222)] + TORSO)
    legs(m, FIELD_DARK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, FIELD, until=0.62)
    points(m, FIELD)
    apron(m, APRON_LEATHER, BLACK, hem=0.345, dirt=rgb("6b4a37"))
    belt_out(m, BLACK, STEEL)
    for x in (-1, 1):
        with m.at(m.front(0.072 * x, 1.150, 0.020), "chest"):
            m.box((0, 0, -0.004), (0.036, 0.034, 0.010), STEEL, ANY)
            m.box((0, 0, -0.008), (0.018, 0.016, 0.006), BLACK, ANY)
    buttons(m, (0,), (1.215,), STEEL)
    pouches(m, (38, 62), BLACK, STEEL, d=0.064)
    with m.at(m.spot(-42, 0.850, 0.030), sway(-1), roll=8, upright=True):
        pliers(m, 0.270, GUNMETAL)
        m.box((0, -0.004, -0.008), (0.050, 0.030, 0.050), BLACK, ANY)
    with m.at(m.back(0, 1.080, 0.010), "chest", upright=True):
        bag(m, 0.200, 0.220, 0.070, BLACK, GUNMETAL, STEEL, (), sides=False)
        for x, long in ((-0.055, 0.32), (0.055, 0.30)):
            m.tube([(x, 0.125, -0.094), (x, 0.125 - long, -0.094)], 0.012, rgb("77664a"), ANY, 6)
        m.box((0.030, -0.075, -0.096), (0.085, 0.062, 0.014), STEEL, ANY)
        m.box((0, -0.010, -0.106), (0.250, 0.024, 0.008), BLACK, ANY, (0, 0, 24))
        for x in (-1, 1):
            m.box((0.128 * x, -0.040, -0.040), (0.050, 0.130, 0.060), CLOTH, ANY, bevel=0.008)
            m.box((0.128 * x, 0.010, -0.040), (0.056, 0.030, 0.066), shade(CLOTH, 0.10), ANY)
    with m.at(m.back(0.120, 0.840, 0.014), "hips", upright=True):
        pouch(m, BLACK, STEEL)
    arms(m, FIELD, rolled=True, glove=BLACK, gauntlet=True)
    face(m, eyes=False, mouth="frown", hair=DARK_HAIR)
    round_goggles(m)
    flared_helmet(m, band=True)
    return m


def belt_out(m, color, buckle):
    """A belt over an apron."""
    band(m, 0.832, 0.882, 0.024, color)
    with m.at(m.front(0, 0.857, 0.026), "hips"):
        m.box((0, 0, -0.005), (0.070, 0.062, 0.014), buckle, ANY, bevel=0.008)
        m.box((0, 0, -0.011), (0.038, 0.032, 0.008), color, ANY)


def enemy_medic():
    m = Body(24)
    legs(m, FIELD_DARK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, FIELD)
    field_kit(m)
    buttons(m, (0,), (1.20, 1.13, 1.00, 0.920), STEEL)
    for x in (-1, 1):
        pocket(m, 0.080 * x, 1.075, FIELD, STEEL, (0.090, 0.090))
        pocket(m, 0.100 * x, 0.720, FIELD, STEEL, bone="hips")
    suspenders(m, BLACK, STEEL, 0.132)
    medic_bags(m, BLACK, shade(BLACK, 0.04), shade(BLACK, 0.12), STEEL)
    arms(m, FIELD)
    armband(m)
    face(m, brow=(-11, 0.022, 0.010), mouth="smile", hair=rgb("5a4030"))
    glasses(m)
    flared_helmet(m, chin=False)
    return m


def enemy_officer():
    m = Body(25, coat_rows(0.330, a=0.258, b=0.210))
    legs(m, FIELD_DARK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, FIELD, until=0.735)
    skirt(m, FIELD, 0.330)
    lapels(m, FIELD, NAVY, 0.150, 0.130, tie=shade(NAVY, -0.3), flaps=False)
    big_collar(m, NAVY, 1.04)
    seam(m, 0.066, 0.89, 1.10, FIELD)
    buttons(m, (-0.055, 0.055), (0.910,), STEEL, 0.013)
    buttons(m, (-0.055, 0.055), (0.755,), STEEL, 0.013, 0.020)
    belt(m, BLACK, STEEL)
    for x in (-1, 1):
        with m.at(m.front(0.155 * x, 0.745, 0.012), "hips"):
            m.box((0, 0, -0.006), (0.094, 0.042, 0.016), shade(FIELD, 0.08), ANY, (0, 0, 8 * x), bevel=0.006)
        with m.at(m.back(0.070 * x, 0.857, 0.012), "hips"):
            m.tube([(0, 0, 0), (0, 0, -0.008)], 0.013, STEEL, ANY, 6)
    m.lay([m.back(0.120, 1.17, 0.010), m.back(0.03, 1.03, 0.010), m.back(-0.10, 0.88, 0.012)], 0.026, BLACK)
    hang_binoculars(m, BLACK)
    arms(m, FIELD, glove=BLACK, cuff=shade(FIELD, 0.06))
    face(m, brow=(16, 0.022, -0.002), stern=True, mouth="frown", hair=DARK_HAIR)
    moustache(m, "handlebar", rgb("4a3222"))
    monocle(m)
    officer_cap(m, FIELD_HELMET, BLACK, shade(STEEL, 0.25), shade(STEEL, 0.35), rgb("26282d"), BLACK)
    return m


def enemy_mechanic():
    m = Body(26, tucked(1.05))
    legs(m, WORK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, WORK, WORK)
    lapels(m, WORK, rgb("a39c86"), 0.13)
    seam(m, 0, 0.89, 1.12, WORK)
    buttons(m, (0,), (1.08, 0.99, 0.91), GUNMETAL)
    for x in (-1, 1):
        pocket(m, 0.100 * x, 1.055, WORK, GUNMETAL)
        with m.at(m.back(0.105 * x, 0.750, 0.002), "hips"):
            m.box((0, 0, -0.004), (0.095, 0.028, 0.014), shade(WORK, 0.10), ANY)
    belt(m, BLACK, STEEL, big=True)
    with m.at(m.spot(72, 0.840, 0.014), sway(1), upright=True):
        for x in (-0.028, 0.028):
            with m.at(Spot((x, 0, 0), (0, 0, -1)), ANY):
                screwdriver(m, rgb("6b4a30"))
        m.box((0, -0.004, -0.016), (0.090, 0.036, 0.036), LEATHER, ANY)
    with m.at(m.spot(-72, 0.750, 0.014), sway(-1), roll=180, upright=True):
        wrench(m, 0.250, 1.25)
    m.box((-0.222, 0.850, -0.060), (0.030, 0.034, 0.050), BLACK, "hips", (0, 20, 0))
    with m.at(m.back(0, 1.115, -0.008), "chest", upright=True):
        bedroll(m, CLOTH, BLACK, 0.170, 0.060)
    for x in (-1, 1):
        m.lay([m.back(0.082 * x, 1.17, 0.010), Spot((0.120 * x, 1.262, 0.050), (0, 1, 0.5))], 0.026, BLACK)
    oil = rgb("3f3c3d")
    dirty(m, [(m.front(0.130, 1.150, 0.001), 0.080), (m.front(-0.135, 0.960, 0.001), 0.070),
              (m.front(0.060, 0.950, 0.001), 0.070), (m.front(-0.045, 1.170, 0.004), 0.050)], oil)
    for side, y in (("r", 0.395), ("l", 0.380)):
        dirty(m, [(leg_spot(side, y, (0.15, 0, -1), 0.110), 0.095)], rgb("43382f"),
              {"thigh_" + side: 0.5, "shin_" + side: 0.5})
        dirty(m, [(leg_spot(side, 0.560, (0.3, 0, -1), 0.112), 0.060)], oil, "thigh_" + side)
    arms(m, WORK, rolled=True, tab=False, slim=1.06)
    for side, way in (("r", (0.8, 0, -1)), ("l", (-1, 0, -0.6))):
        dirty(m, [(sleeve_spot(side, 0.850, way, 0.0545), 0.040)], rgb("a27356"), "forearm_" + side)
    face(m, brow=(17, 0.030, -0.004), stern=True, mouth="frown", jaw=1.08, stubble=0.42, neck=0.016,
         nose_size=(1.2, 1.0), hair=DARK_HAIR)
    work_cap(m, CAP_GREY, flaps=True)
    return m


def enemy_cook():
    m = Body(27, tucked(0.94))
    legs(m, FIELD_DARK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, FIELD, FIELD_DARK)
    points(m, FIELD)
    m.rows = apron_rows(m.rows, 0.240, 0.214)
    buttons(m, (0,), (1.215,), STEEL)
    apron(m, LINEN, shade(LINEN, 0.05), hem=0.350, dirt=rgb("bda183"))
    band(m, 0.836, 0.880, 0.022, BLACK)
    with m.at(m.front(0, 0.858, 0.022), "hips"):
        m.box((0, 0, -0.005), (0.070, 0.056, 0.014), STEEL, ANY, bevel=0.008)
        m.tube([(0, 0, -0.010), (0, 0, -0.015)], 0.017, shade(STEEL, 0.15), ANY, 8)
    with m.at(m.back(0, 0.850, 0.024), "hips"):
        bow(m, shade(LINEN, 0.10))
    with m.at(m.spot(-72, 0.850, 0.026), sway(-1), upright=True, roll=-6):
        ladle(m, shade(STEEL, -0.1))
    arms(m, FIELD, rolled=True, slim=0.86)
    pale = rgb("dba883")
    face(m, skin=pale, brow=(-22, 0.022, 0.006), mouth="frown", jaw=0.90, nose_size=(0.95, 1.12), neck=-0.010,
         hair=rgb("54402f"))
    for x in (-1, 1):  # tired eyes
        m.box((0.062 * x, 1.474, -0.1525), (0.050, 0.010, 0.010), shade(pale, -0.22), "head", (0, 0, -12 * x))
        m.box((0.060 * x, 1.517, -0.153), (0.050, 0.014, 0.020), shade(pale, -0.10), "head", (0, 0, -14 * x))
    moustache(m, "droopy", rgb("4b3527"))
    chef_hat(m, shade(WHITE, -0.05), droop=0.10)
    return m


def enemy_tanker():
    m = Body(28, tucked())
    legs(m, FIELD, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, TANK_BLACK, FIELD)
    lapels(m, TANK_BLACK, CLOTH, 0.160, 0.140, look=0.10)
    m.loft([m.ring(0.790, 0.018), m.ring(0.850, 0.010)], shade(TANK_BLACK, 0.04), "hips",
           bottom=shade(TANK_BLACK, -0.4))
    belt(m, BLACK, STEEL, big=True, low=0.838)
    m.lay([m.front(0.060, y, 0.003) for y in (0.90, 0.98, 1.05, 1.10)], 0.012, shade(TANK_BLACK, 0.16))
    buttons(m, (0.082, -0.040), (0.930, 0.990), STEEL, 0.010)
    arms(m, TANK_BLACK, glove=rgb("443a34"), cuff=shade(TANK_BLACK, 0.08))
    for x in (-1, 1):  # goggles around the neck
        with m.at(m.front(0.046 * x, 1.222, 0.030), "chest", roll=8 * x):
            m.tube([(0, 0, 0.012), (0, 0, -0.018)], (0.038, 0.028), GUNMETAL, ANY, 8)
            m.tube([(0, 0, -0.010), (0, 0, -0.021)], (0.028, 0.019), GLASS, ANY, 8)
    m.lay([m.front(-0.072, 1.190, 0.024), m.front(-0.076, 1.10, 0.020), m.front(-0.072, 1.045, 0.018)], 0.008, GUNMETAL)
    with m.at(m.front(-0.072, 1.035, 0.014), "chest"):
        m.box((0, 0, -0.006), (0.020, 0.036, 0.018), GUNMETAL, ANY)
    face(m, brow=(15, 0.024, 0.0), stern=True, mouth="flat", ears=False, hair=rgb("64452d"), brow_color=rgb("55391f"))
    side_cap(m, TANK_BLACK, piping=shade(STEEL, 0.15))
    headphones(m)
    return m


def enemy_carrier():
    m = Body(29, tucked())
    legs(m, FIELD_DARK, "boots", GREY_BOOT, GREY_SOLE)
    trunk(m, FIELD, FIELD_DARK)
    lapels(m, FIELD, shade(SKIN, -0.06), 0.085)
    seam(m, 0, 0.89, 1.15, FIELD)
    buttons(m, (0,), (1.12, 1.04, 0.96), STEEL)
    m.loft([m.ring(0.795, 0.012), m.ring(0.850, 0.006)], shade(FIELD, 0.02), "hips", bottom=shade(FIELD, -0.4))
    for x in (-1, 1):
        pocket(m, 0.080 * x, 1.060, FIELD, STEEL, (0.082, 0.095))
    suspenders(m, BLACK, STEEL, 0.095, 0.024)
    belt(m, BLACK, STEEL, big=True)
    load = frame(m, rgb("8f6b3c"))
    m.box((0, 0.800, 0.275), (0.300, 0.024, 0.130), shade(rgb("8f6b3c"), -0.06), "chest")
    load.point.y = 0.966
    with m.at(load, "chest"):
        jerrycan(m)
    arms(m, FIELD, rolled=True)
    face(m, brow=(12, 0.026, -0.002), stern=True, mouth="frown", stubble=0.10, hair=DARK_HAIR)
    work_cap(m, FIELD_HELMET, flaps=True)
    return m


PEOPLE = [enemy_soldier, machine_gunner, engineer, medic, officer, mechanic, cook, tanker, carrier,
          enemy_machine_gunner, enemy_engineer, enemy_medic, enemy_officer, enemy_mechanic, enemy_cook, enemy_tanker,
          enemy_carrier]


def main():
    only = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for person in PEOPLE:
        name = person.__name__
        if not only or name in only:
            write_glb(os.path.join(OUT, name + ".glb"), name, low_poly_faces(person()), BONES)


if __name__ == "__main__":
    main()
