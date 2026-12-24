"""Builds our extra weapons from docs/references/weapons_extra.jpg.

    blender -b --python-exit-code 1 -P tools/blender/weapons_extra.py

Hand weapons point along -z with the origin at the grip; the left hand holds them near (0, -0.01, -0.30).
The medium machine gun turns around its origin, which sits 0.36 m above the ground on its tripod.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, low_poly_faces, rgb, shade, write_glb  # noqa: E402
from soldier import BRASS, GUNMETAL, OUT, STEEL, WOOD  # noqa: E402

GRIP = rgb("6b4a35")
DARK = shade(GUNMETAL, -0.62)
GLASS = rgb("7fa3ad")
LINK = shade(GUNMETAL, -0.35)
OLIVE = rgb("687047")
TIP = rgb("b3743f")
PIVOT = 0.36


class Drawn(Model):
    """A model traced from a side view on a reference picture: x and y in its pixels (the muzzle to the right),
    widths in metres. origin: the pixel of the model's (0, 0, 0); k: metres in a pixel."""

    def __init__(self, origin, k):
        super().__init__({})
        self.origin, self.k = origin, k

    def at(self, px, py, x=0.0):
        return Vector((x, (self.origin[1] - py) * self.k, (self.origin[0] - px) * self.k))

    def slab(self, outline, width, color, chamfer=0.005, x=0.0, puff=None, edge=0.10, **kw):
        """The outline cut from a plate, with light chamfered edges. puff: a pixel inside the outline, raised to a
        low peak with a facet to every edge (for carved wood). chamfer 0: a plain plate for small parts."""
        points = [self.at(*p) for p in outline]
        n = len(points)
        w = width / 2
        if not chamfer:
            self.loft([[Vector((x + dx, p.y, p.z)) for p in points] for dx in (-w, w)], color, "", **kw)
            return
        inner = _inset(points, chamfer)
        verts = [Vector((x + dx, p.y, p.z)) for dx, ring in
                 ((-w, inner), (chamfer - w, points), (w - chamfer, points), (w, inner)) for p in ring]
        faces, colors = [], []
        for r in range(3):
            for i in range(n):
                j = (i + 1) % n
                faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
                colors.append(color if r == 1 else shade(color, edge))
        if puff:
            for base, dx in ((0, -w - 0.003), (3 * n, w + 0.003)):
                verts.append(self.at(*puff, x + dx))
                for i in range(n):
                    side = (base + i, base + (i + 1) % n, len(verts) - 1)
                    faces.append(side if base else side[::-1])
                    colors.append(color)
        else:
            faces += [tuple(reversed(range(n))), tuple(3 * n + i for i in range(n))]
            colors += [color, color]
        self.add(verts, faces, colors, "", **kw)

    def stock(self, sections, color, chamfer=0.008, **kw):
        """Wood along the gun, an octagon at every section: (top x, top y, bottom x, bottom y, half width)."""
        rings = []
        for tx, ty, bx, by, w in sections:
            top, low = self.at(tx, ty), self.at(bx, by)
            c = chamfer / (top - low).length
            rings.append([top.lerp(low, t) + Vector((sx * wide, 0, 0)) for sx, wide, t in
                          ((-1, w, 1 - c), (-1, w - chamfer, 1), (1, w - chamfer, 1), (1, w, 1 - c),
                           (1, w, c), (1, w - chamfer, 0), (-1, w - chamfer, 0), (-1, w, c))])
        # every side is split into two facets, each with its own tint
        verts = [p for ring in rings for p in ring]
        faces = [tuple(range(7, -1, -1)), tuple(len(verts) - 8 + i for i in range(8))]
        for r in range(0, len(verts) - 8, 8):
            for i in range(8):
                a, b, c, d = r + i, r + (i + 1) % 8, r + 8 + (i + 1) % 8, r + 8 + i
                faces += [(a, b, c), (a, c, d)] if (r // 8 + i) % 2 else [(a, b, d), (b, c, d)]
        self.add(verts, faces, color, "", jitter=0.085, **kw)

    def turned(self, rings, py, color, sides=8, x=0.0, phase=0.5, **kw):
        """Turned on a lathe along the gun: rings of (x, radius) in pixels. Two at one x make a step; going back
        makes a hollow end."""
        self.loft([[self.at(px, py, x) + Vector((r * self.k * math.cos(math.tau * (i + phase) / sides),
                                                 r * self.k * math.sin(math.tau * (i + phase) / sides), 0))
                    for i in range(sides)] for px, r in rings], color, "", **kw)

    def muzzle(self, rings, py, color, bore, sides=8, x=0.0, **kw):
        """turned() with a dark hole of radius bore in the front end."""
        end = rings[-1][0]
        bands = color if isinstance(color, list) else [color] * (len(rings) - 1)
        self.turned(rings + [(end, bore), (end - bore * 0.8, bore)], py, bands + [shade(bands[-1], 0.1), DARK], sides, x, **kw)

    def rod(self, points, radius, color, sides=6, **kw):
        """A tube through (x, y[, sideways in metres]); the radius is in metres."""
        self.tube([self.at(*p) for p in points], radius, color, "", sides, **kw)

    def across(self, px, py, r, x0, x1, color, sides=8):
        """A pin or knob lying sideways; the radius is in pixels."""
        center = self.at(px, py)
        self.loft([[Vector((x, center.y + r * self.k * math.sin(math.tau * (i + 0.5) / sides),
                            center.z + r * self.k * math.cos(math.tau * (i + 0.5) / sides))) for i in range(sides)]
                   for x in (x0, x1)], color, "")

    def mark(self, outline, x, color, both=True):
        """A flat shape just above a side: slots, holes, screws."""
        for sx in ((-1, 1) if both else (1 if x > 0 else -1,)):
            self.add([self.at(px, py, sx * (abs(x) + 0.0012)) for px, py in outline], [tuple(range(len(outline)))],
                     color, "", jitter=0.0)

    def dot(self, px, py, r, x, color, both=True, sides=6):
        self.mark([(px + r * math.cos(math.tau * i / sides), py + r * math.sin(math.tau * i / sides))
                   for i in range(sides)], x, color, both)

    def top_mark(self, x0, x1, py, width, color):
        """A dark slot on a top face, cut lengthwise."""
        cut = min(width * 0.35 / self.k, abs(x1 - x0) * 0.3)
        y = -0.0012 / self.k
        self.add([self.at(px, py + y, sx * width / 2 * w) for px, sx, w in
                  ((x0, 1, 0.5), (x0 + cut, 1, 1), (x1 - cut, 1, 1), (x1, 1, 0.5), (x1, -1, 0.5), (x1 - cut, -1, 1),
                   (x0 + cut, -1, 1), (x0, -1, 0.5))], [tuple(range(8))], color, "", jitter=0.0)

    def holes(self, spots, py, r, size, color=DARK, sides=8):
        """Holes in a turned jacket of radius r (pixels), rings of them at the pixels spots, on its upper flats."""
        flat = r * math.cos(math.pi / sides) * self.k + 0.0012
        for i, px in enumerate(spots):
            for k in range(sides // 2 + 1):
                if (i + k) % 2:
                    continue
                a = math.tau * k / sides
                out, up = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
                middle = self.at(px, py) + out * flat
                self.add([middle + (up * math.sin(t) + Vector((0, 0, 1)) * math.cos(t)) * size * self.k
                          for t in (math.tau * j / 6 for j in range(6))], [tuple(range(6))], color, "", jitter=0.0)

    def hoop(self, center, radius, thick, axis, color, count=8):
        """A ring of wire around the axis "x" or "z"; the radii are in metres."""
        verts, faces = [], []
        for i in range(count):
            a = math.tau * (i + 0.5) / count
            out = Vector((0, math.sin(a), math.cos(a))) if axis == "x" else Vector((math.cos(a), math.sin(a), 0))
            along = Vector((1, 0, 0)) if axis == "x" else Vector((0, 0, 1))
            verts += [center + out * (radius + s * thick) + along * t * thick for s, t in ((1, 0), (0, 1), (-1, 0), (0, -1))]
            for k in range(4):
                j = (i + 1) % count
                faces.append((i * 4 + k, i * 4 + (k + 1) % 4, j * 4 + (k + 1) % 4, j * 4 + k))
        self.add(verts, faces, color, "")

    def guard(self, points, color=GUNMETAL, trigger=None):
        self.rod(points, 0.0055, color, 4)
        if trigger:
            self.rod(trigger, 0.0045, shade(STEEL, -0.15), 4)

    def belt(self, points, length, r, color=BRASS, tip=TIP):
        """Cartridges lying along the gun and hanging one under another at points (x pixel, y pixel, sideways)."""
        spots = [self.at(*p) for p in points]
        out = []
        for i in range(len(spots)):
            along = spots[min(i + 1, len(spots) - 1)] - spots[max(i - 1, 0)]
            out.append(Vector((along.y, -along.x, 0)))
        self.ribbon(spots, out, length * 0.26, r * 0.92, LINK, "")
        for p in spots:
            self.loft([[p + Vector((k * r * math.cos(math.tau * i / 5), k * r * math.sin(math.tau * i / 5), z * length))
                        for i in range(5)] for z, k in ((0.45, 1.0), (-0.16, 0.95), (-0.55, 0.22))],
                      [color, tip], "", bottom=shade(color, -0.25), jitter=0.08)


def _inset(points, d):
    """The outline (in the y-z plane) pulled in by d."""
    n = len(points)
    area = sum(points[i].z * points[(i + 1) % n].y - points[(i + 1) % n].z * points[i].y for i in range(n))
    s = 1 if area > 0 else -1
    out = []
    for i, p in enumerate(points):
        a, b = p - points[i - 1], points[(i + 1) % n] - p
        na = Vector((0, a.z, -a.y)).normalized() * s
        nb = Vector((0, b.z, -b.y)).normalized() * s
        out.append(p + (na + nb) * (d / max(0.4, 1 + na.dot(nb))))
    return out


def bolt_handle(m, px, py, down, back):
    """From the receiver out to the right and down, with a ball at the end."""
    m.rod([(px, py, 0.008), (px, py + 4, 0.030), (px - back, py + down, 0.046)], 0.0065, STEEL, 5)
    x, y = px - back, py + down + 4
    m.rod([(x, y - 9, 0.044), (x, y, 0.049), (x, y + 13, 0.054)], [0.009, 0.0155, 0.009], shade(STEEL, 0.08), 5)


def semi_rifle():
    m = Drawn((489, 222), 0.0008)
    m.slab([(121, 226), (138, 222), (152, 370), (136, 374)], 0.042, GUNMETAL, 0.006)
    m.stock([(137, 222, 151, 370, 0.0195), (355, 213, 340, 297, 0.0225), (388, 226, 396, 312, 0.0200),
             (415, 222, 424, 290, 0.0180), (462, 197, 468, 262, 0.0185), (530, 192, 530, 254, 0.0225),
             (680, 190, 680, 254, 0.0225), (745, 186, 738, 242, 0.0215), (985, 183, 985, 216, 0.0190)], WOOD)
    m.stock([(716, 153, 716, 190, 0.0175), (985, 156, 985, 190, 0.0180)], shade(WOOD, 0.06))
    m.stock([(995, 159, 995, 215, 0.0195), (1184, 163, 1184, 212, 0.0185)], shade(WOOD, 0.03))
    m.slab([(980, 154), (999, 154), (999, 219), (980, 219)], 0.044, GUNMETAL)
    m.slab([(1182, 158), (1200, 160), (1200, 214), (1182, 216)], 0.042, GUNMETAL)
    m.slab([(768, 150), (782, 150), (782, 190), (768, 190)], 0.040, GUNMETAL, 0)
    m.muzzle([(1190, 14), (1338, 13), (1338, 11), (1363, 11)], 177, GUNMETAL, 6)
    m.turned([(1190, 12), (1330, 12), (1346, 9)], 197, shade(GUNMETAL, 0.08), 6)
    m.slab([(1304, 170), (1306, 143), (1318, 136), (1331, 143), (1333, 170)], 0.012, GUNMETAL, 0)
    m.rod([(1199, 208), (1199, 234)], 0.005, GUNMETAL, 4)
    # the receiver with the rear sight, the bolt and its rod on the right
    m.slab([(458, 200), (468, 172), (512, 162), (590, 172), (650, 166), (720, 154), (722, 200)], 0.038, GUNMETAL, 0.007)
    m.slab([(512, 166), (516, 146), (528, 138), (541, 144), (548, 154), (592, 168)], 0.026, shade(GUNMETAL, 0.05), 0.004)
    m.across(529, 158, 13, -0.024, 0.024, shade(GUNMETAL, -0.1))
    m.top_mark(590, 700, 164, 0.018, DARK)
    m.slab([(655, 176), (838, 176), (872, 184), (838, 192), (655, 192)], 0.012, shade(STEEL, -0.08), 0.003, x=0.0205)
    m.rod([(664, 183, 0.020), (664, 178, 0.044)], 0.008, STEEL, 6)
    m.slab([(572, 246), (668, 246), (662, 262), (578, 262)], 0.032, GUNMETAL, 0)
    m.guard([(478, 254), (484, 280), (508, 290), (534, 280), (546, 252)], trigger=[(508, 252), (504, 276)])
    m.dot(262, 292, 13, 0.0222, STEEL)
    return m


def sniper_rifle():
    m = Drawn((1538, 289), 0.0008)
    m.slab([(1184, 297), (1201, 293), (1214, 436), (1198, 440)], 0.042, GUNMETAL, 0.006)
    m.stock([(1200, 293, 1213, 436, 0.0195), (1415, 280, 1398, 362, 0.0225), (1450, 291, 1464, 377, 0.0200),
             (1532, 258, 1536, 324, 0.0190), (1600, 254, 1600, 322, 0.0230),
             (1850, 247, 1850, 307, 0.0220), (2065, 245, 2065, 294, 0.0195),
             (2298, 248, 2298, 288, 0.0175)], WOOD)
    m.stock([(1893, 224, 1893, 250, 0.0175), (2065, 229, 2065, 252, 0.0175)], shade(WOOD, 0.06))
    m.mark([(1800, 260), (1950, 260), (1962, 268), (1950, 276), (1800, 276), (1790, 268)], 0.0222, shade(WOOD, -0.45))
    m.slab([(2061, 226), (2077, 226), (2077, 298), (2061, 298)], 0.044, GUNMETAL, 0)
    m.slab([(2294, 236), (2358, 236), (2358, 288), (2294, 291)], 0.039, GUNMETAL, 0.006)
    m.muzzle([(1880, 15), (2474, 12)], 247, GUNMETAL, 7, 6)
    m.slab([(2408, 240), (2416, 226), (2428, 212), (2446, 212), (2448, 240)], 0.012, GUNMETAL, 0)
    # the action
    m.turned([(1532, 13), (1562, 20), (1640, 20), (1652, 17), (1745, 17)], 246, GUNMETAL, 6, phase=0)
    m.slab([(1738, 262), (1738, 230), (1800, 224), (1880, 228), (1896, 236), (1896, 262)], 0.040, GUNMETAL, 0.007)
    m.mark([(1648, 238), (1730, 238), (1730, 252), (1648, 252)], 0.0150, STEEL)
    bolt_handle(m, 1598, 250, 34, 10)
    m.slab([(1630, 314), (1768, 312), (1760, 324), (1636, 326)], 0.032, GUNMETAL, 0)
    m.guard([(1546, 322), (1552, 348), (1578, 359), (1604, 348), (1614, 322)], trigger=[(1578, 322), (1574, 345)])
    # the scope on two mounts
    m.turned([(1514, 24), (1560, 24), (1588, 14), (1800, 14), (1832, 26), (1880, 28), (1880, 22), (1874, 21)], 187,
             [shade(GUNMETAL, k) for k in (0.08, -0.05, 0.03, -0.05, 0.08, 0.15)] + [GLASS], 7, bottom=GLASS)
    m.rod([(1711, 196), (1711, 151)], 0.0140, shade(GUNMETAL, 0.12), 7)
    m.rod([(1711, 187, 0.0), (1711, 187, 0.028)], 0.0120, shade(GUNMETAL, 0.12), 6)
    for px in (1637, 1770):
        m.slab([(px - 13, 168), (px + 13, 168), (px + 13, 236), (px - 13, 236)], 0.032, shade(GUNMETAL, 0.12), 0)
    m.slab([(1612, 220), (1790, 220), (1790, 234), (1612, 234)], 0.024, GUNMETAL, 0)
    return m


def shotgun():
    m = Drawn((505, 572), 0.00085)
    m.slab([(121, 569), (138, 565), (152, 713), (136, 717)], 0.042, GUNMETAL, 0.006)
    m.stock([(137, 565, 151, 713, 0.0195), (366, 546, 352, 642, 0.0225), (394, 564, 405, 654, 0.0200),
             (432, 558, 440, 624, 0.0180), (505, 526, 516, 586, 0.0200)], WOOD)
    m.slab([(494, 532), (556, 496), (716, 496), (716, 578), (600, 578), (512, 588)], 0.048, GUNMETAL, 0.010)
    m.mark([(584, 506), (680, 506), (684, 528), (588, 532), (580, 522)], 0.0240, DARK, both=False)
    m.mark([(592, 518), (676, 516), (678, 527), (592, 530)], 0.0245, STEEL, both=False)
    m.dot(690, 556, 6, 0.0240, STEEL)
    m.slab([(533, 488), (546, 486), (572, 502), (556, 512)], 0.014, STEEL, 0)
    m.guard([(502, 584), (508, 612), (530, 623), (552, 612), (564, 578)], trigger=[(534, 580), (528, 606)])
    m.muzzle([(710, 18), (1291, 18)], 517, GUNMETAL, 10)
    # the pierced heat shield
    m.turned([(817, 23), (1162, 23)], 514, shade(GUNMETAL, 0.09))
    m.holes(range(852, 1150, 56), 514, 23, 7)
    m.turned([(716, 17), (1156, 17)], 556, shade(GUNMETAL, -0.06), 6)
    ribs = []
    for i in range(7):
        px = 838 + i * 29
        ribs += [(px, 24), (px + 5, 32), (px + 24, 32)]
    m.turned(ribs + [(1041, 24)], 557, [shade(WOOD, -0.22), WOOD, shade(WOOD, -0.22)] * 7, 6, phase=0)
    # the bayonet lug
    m.slab([(1160, 528), (1288, 528), (1288, 556), (1268, 556), (1262, 546), (1208, 546), (1192, 560), (1188, 590),
            (1162, 590)], 0.022, GUNMETAL, 0)
    m.slab([(1250, 502), (1254, 490), (1266, 490), (1268, 502)], 0.010, BRASS, 0)
    return m


def pistol():
    m = Drawn((378, 822), 0.00068)
    m.slab([(306, 786), (318, 757), (332, 748), (640, 748), (658, 756), (658, 814), (644, 824), (580, 824), (576, 802),
            (306, 802)], 0.034, GUNMETAL, 0.006)
    m.slab([(268, 822), (300, 806), (306, 798), (580, 798), (580, 824), (500, 826), (432, 832), (412, 850), (378, 994),
            (274, 986), (272, 966), (306, 860), (294, 834)], 0.028, shade(GUNMETAL, -0.06), 0.004)
    m.slab([(344, 808), (400, 812), (394, 850), (358, 988), (288, 978), (296, 934)], 0.040, WOOD, 0.005, puff=(345, 905))
    for px, py in ((368, 830), (320, 962)):
        m.dot(px, py, 7, 0.0232, STEEL)
    m.mark([(436, 754), (494, 754), (490, 773), (440, 773)], 0.0170, STEEL, both=False)
    m.top_mark(438, 492, 748, 0.020, STEEL)
    for i in range(5):
        px = 344 + i * 12
        m.mark([(px, 762), (px + 5, 762), (px + 5, 797), (px, 797)], 0.0170, DARK)
    m.slab([(286, 762), (298, 758), (312, 768), (324, 780), (308, 792)], 0.012, STEEL, 0.003)
    m.slab([(338, 752), (344, 740), (354, 740), (356, 752)], 0.020, DARK, 0.002)
    m.slab([(626, 752), (634, 741), (648, 744), (650, 752)], 0.008, DARK, 0.002)
    m.turned([(650, 17), (662, 17), (662, 11), (652, 11)], 778, [STEEL, STEEL, DARK], 8)
    m.guard([(424, 826), (426, 864), (450, 880), (482, 872), (494, 826)], trigger=[(452, 826), (446, 858)])
    m.rod([(396, 854, -0.022), (396, 854, 0.022)], 0.007, STEEL, 6)
    return m


def revolver():
    m = Drawn((872, 836), 0.0006)
    m.slab([(826, 814), (862, 824), (874, 856), (854, 900), (850, 992), (754, 992), (756, 966), (786, 884)], 0.040, WOOD,
           0.007, puff=(818, 906))
    m.dot(838, 862, 11, 0.0228, STEEL)
    m.slab([(836, 812), (872, 792), (902, 752), (925, 746), (1046, 746), (1048, 800), (1034, 862), (990, 864), (905, 862),
            (868, 856)], 0.023, GUNMETAL, 0.005)
    # the drum with its flutes
    m.turned([(916, 38), (926, 46), (1002, 46), (1012, 39)], 796, shade(GUNMETAL, 0.12), 9, phase=0.25)
    for a in range(6):
        angle = math.tau * (a + 0.5) / 6
        up, side = math.sin(angle), math.cos(angle)
        m.rod([(958, 796 - up * 41, side * 41 * m.k), (1014, 796 - up * 41, side * 41 * m.k)], 0.0048, DARK, 4)
    m.muzzle([(1040, 21), (1090, 19), (1273, 19)], 769, GUNMETAL, 9)
    m.slab([(1040, 750), (1200, 750), (1200, 758), (1040, 758)], 0.012, shade(GUNMETAL, -0.1), 0.002)
    m.slab([(1202, 756), (1242, 732), (1262, 734), (1268, 756)], 0.010, GUNMETAL, 0.002)
    m.turned([(1040, 9), (1140, 9), (1140, 12), (1152, 10)], 797, STEEL, 6)
    m.slab([(848, 756), (864, 754), (880, 768), (894, 756), (908, 770), (890, 794), (868, 790)], 0.012, STEEL, 0.003)
    m.slab([(898, 750), (902, 734), (914, 734), (926, 750)], 0.018, DARK, 0.002)
    m.guard([(908, 858), (910, 896), (936, 920), (972, 916), (994, 892), (998, 860)],
            trigger=[(944, 858), (938, 880), (948, 902)])
    return m


def medium_machine_gun():
    m = Drawn((1915, 668), 0.0009)
    m.slab([(1540, 566), (1940, 566), (1940, 690), (1540, 690)], 0.078, GUNMETAL, 0.007, puff=(1650, 628))
    m.slab([(1536, 664), (1732, 664), (1732, 694), (1536, 694)], 0.090, shade(GUNMETAL, 0.07), 0)
    for i in range(4):
        m.dot(1562 + i * 48, 678, 6, 0.0450, STEEL)
    m.slab([(1676, 570), (1684, 554), (1932, 556), (1946, 570), (1946, 594), (1676, 580)], 0.084, shade(GUNMETAL, 0.05), 0)
    m.slab([(1552, 570), (1556, 530), (1622, 526), (1634, 546), (1680, 550), (1692, 570)], 0.044, shade(GUNMETAL, -0.08), 0.005)
    m.slab([(1562, 530), (1562, 482), (1572, 482), (1572, 530)], 0.034, GUNMETAL, 0)
    m.slab([(1924, 558), (1926, 536), (1936, 536), (1938, 558)], 0.012, GUNMETAL, 0)
    m.across(1568, 540, 10, -0.030, 0.030, STEEL, 6)
    # the buffer and the grip at the back
    m.turned([(1442, 21), (1476, 21), (1480, 17), (1545, 17)], 622, GUNMETAL)
    m.slab([(1440, 636), (1492, 640), (1480, 690), (1470, 746), (1410, 740), (1430, 690)], 0.038, GRIP, 0.007,
           puff=(1452, 692))
    m.rod([(1540, 664), (1518, 672), (1512, 694)], 0.006, STEEL, 4)
    # the cocking handle in its slot
    m.mark([(1668, 606), (1800, 606), (1800, 618), (1668, 618)], 0.0390, DARK)
    m.rod([(1776, 612, 0.036), (1776, 612, 0.074)], 0.009, STEEL, 6)
    # the pierced jacket
    m.turned([(1935, 36), (1964, 31), (2398, 31), (2412, 26)], 627, shade(GUNMETAL, 0.05))
    m.holes(range(2004, 2385, 60), 627, 31, 10)
    m.muzzle([(2405, 23), (2476, 23)], 627, GUNMETAL, 11)
    # the feed and the belt
    m.slab([(1806, 588), (1902, 588), (1902, 626), (1806, 626)], 0.032, shade(GUNMETAL, -0.12), 0, x=0.042)
    m.belt([(1842, 612 + i * 22, 0.066 + 0.010 * math.sin(i * 0.42) - i * 0.0012) for i in range(10)], 0.078, 0.0096)
    m.across(1915, 668, 17, -0.056, 0.056, STEEL, 7)
    return m


def medium_machine_gun_tripod():
    """On y = 0; the gun goes to (0, PIVOT, 0)."""
    m = Drawn((0, 0), 1.0)
    steel, green, dark = STEEL, OLIVE, shade(OLIVE, -0.22)
    m.box((0, PIVOT - 0.045, 0), (0.120, 0.022, 0.060), green, "", bevel=0.006)
    for x in (-1, 1):
        m.slab([(-0.024, 0.055 - PIVOT), (-0.024, -PIVOT), (-0.012, -PIVOT - 0.020), (0.012, -PIVOT - 0.020),
                (0.024, -PIVOT), (0.024, 0.055 - PIVOT)], 0.012, green, 0.003, x=0.053 * x)
        m.across(0, -PIVOT, 0.013, 0.058 * x, 0.066 * x, steel, 6)
    m.rod([(0, 0.050 - PIVOT), (0, 0.105 - PIVOT)], [0.047, 0.043], green, 9)
    m.rod([(0, 0.100 - PIVOT), (0, 0.135 - PIVOT)], [0.022, 0.018], dark, 7)
    # the front leg and the two long back ones: a sleeve, a pipe, a foot with a spike
    hub = Vector((0, PIVOT - 0.078, 0))
    for foot in (Vector((0, 0.035, -0.36)), Vector((-0.27, 0.035, 0.58)), Vector((0.27, 0.035, 0.58))):
        start = hub + Vector((foot.x, 0, foot.z)).normalized() * 0.028
        way = foot - start
        m.tube([start, start + way.normalized() * 0.115], [0.027, 0.025], green, "", 6)
        m.tube([start + way.normalized() * 0.09, foot], 0.0165, shade(green, 0.05), "", 6)
        m.tube([foot + Vector((0, 0.012, 0)), foot + Vector((0, -0.004, 0))], [0.040, 0.050], green, "", 8)
        m.tube([foot + Vector((0, -0.003, 0)), foot + Vector((0, -0.035, 0))], [0.026, 0.004], dark, "", 6)
    # a bar between the back legs carries the elevating screw
    k = 0.52
    side = lambda s: hub.lerp(Vector((0.27 * s, 0.035, 0.58)), k)
    for s in (-1, 1):
        d = Vector((0.27 * s, 0.035, 0.58)) - hub
        m.tube([side(s) - d.normalized() * 0.032, side(s) + d.normalized() * 0.032], 0.024, dark, "", 6)
    m.tube([side(-1), side(1)], 0.011, steel, "", 6)
    bar = side(0)
    m.tube([bar + Vector((0, -0.055, 0.006)), Vector((0, PIVOT - 0.032, 0.262))], 0.010, steel, "", 6)
    m.tube([bar + Vector((0, 0.030, -0.006)), bar + Vector((0, 0.052, -0.010))], 0.030, steel, "", 8)
    m.tube([bar + Vector((0, -0.016, 0)), bar + Vector((0, 0.018, 0))], 0.021, dark, "", 7)
    m.box((0, PIVOT - 0.036, 0.262), (0.034, 0.026, 0.030), steel, "")
    return m


def rocket_launcher():
    m = Drawn((714, 1214), 0.00105)
    tube = 1157
    m.turned([(172, 28), (172, 38), (300, 38), (1300, 38), (1344, 49), (1344, 39), (1290, 33)], tube,
             [shade(OLIVE, -0.2), OLIVE, OLIVE, OLIVE, shade(OLIVE, 0.12), DARK], 10, bottom=DARK)
    # the wire cage around the open rear end
    m.hoop(m.at(126, tube), 62 * m.k, 0.0095, "z", GUNMETAL, 10)
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        way = Vector((math.cos(a), math.sin(a), 0)) * m.k
        m.tube([m.at(126, tube) + way * 60, m.at(178, tube) + way * 38], 0.0065, GUNMETAL, "", 4)
    for px in (246, 435):
        m.turned([(px - 12, 42), (px + 12, 42)], tube, GUNMETAL, 10)
    m.turned([(602, 43), (798, 43)], tube, shade(OLIVE, 0.09), 10)
    m.slab([(174, 1124), (178, 1100), (238, 1100), (240, 1106), (262, 1106), (262, 1124)], 0.034, GUNMETAL, 0)
    m.rod([(246, 1202), (632, 1204)], 0.0065, GUNMETAL, 4)
    # the shoulder rest
    m.slab([(472, 1190), (590, 1190), (588, 1216), (540, 1312), (474, 1312), (482, 1284)], 0.044, GUNMETAL, 0.007)
    m.slab([(628, 1190), (794, 1190), (794, 1218), (628, 1218)], 0.040, shade(OLIVE, -0.06), 0.005)
    m.slab([(664, 1214), (730, 1214), (716, 1270), (706, 1338), (690, 1345), (646, 1326), (654, 1284)], 0.040, GRIP, 0.007,
           puff=(686, 1276))
    m.guard([(788, 1214), (788, 1254), (776, 1266), (720, 1264)], shade(OLIVE, -0.05), [(746, 1216), (738, 1246)])
    # the front grip, where the left hand is
    m.turned([(984, 43), (1012, 43)], tube, GUNMETAL, 10)
    m.slab([(980, 1190), (1016, 1190), (1010, 1238), (1016, 1284), (978, 1284), (984, 1238)], 0.036, GUNMETAL, 0.007)
    for px, top in ((998, 1062), (1284, 1068)):
        m.slab([(px - 10, 1122), (px - 5, top), (px + 5, top), (px + 10, 1122)], 0.014, GUNMETAL, 0)
        m.slab([(px - 15, 1124), (px - 12, 1106), (px + 12, 1106), (px + 15, 1124)], 0.034, GUNMETAL, 0)
    return m


def rocket():
    """Fits the launcher's tube; the origin in the middle."""
    m = Drawn((1154, 1290), 0.00105)
    m.turned([(972, 13), (1138, 13), (1138, 17), (1158, 17), (1158, 15), (1212, 32), (1248, 33), (1320, 13), (1322, 11),
              (1341, 7)], 1290, [OLIVE, OLIVE, shade(OLIVE, -0.2), shade(OLIVE, -0.2), OLIVE, shade(OLIVE, 0.08), OLIVE,
                                 STEEL, STEEL], 8)
    m.turned([(970, 9), (968, 8)], 1290, DARK, 8)
    for i in range(4):
        out = Vector((math.cos(math.tau * (i + 0.5) / 4), math.sin(math.tau * (i + 0.5) / 4), 0))
        thin = Vector((-out.y, out.x, 0)) * 0.003
        fin = [(966, 10), (966, 42), (1016, 42), (1046, 10)]
        m.loft([[m.at(px, 1290) + out * r * m.k + thin * s for px, r in fin] for s in (-1, 1)], shade(OLIVE, 0.05), "")
    m.turned([(980, 15), (1000, 15)], 1290, shade(OLIVE, -0.25), 8)
    return m


def grenade():
    """Upright, the origin in the middle of its body."""
    m = Drawn((0, 0), 1.0)
    levels = [(-0.047, 0.018), (-0.036, 0.031), (-0.013, 0.0385), (0.011, 0.037), (0.031, 0.028), (0.043, 0.017)]
    core = [[Vector(((r - 0.0045) * math.cos(math.tau * (i + 0.5) / 8), y, (r - 0.0045) * math.sin(math.tau * (i + 0.5) / 8)))
             for i in range(8)] for y, r in levels]
    m.loft(core, shade(OLIVE, -0.45), "")
    corner = lambda r, a, y: Vector((r * math.cos(a), y, r * math.sin(a)))
    for i in range(8):
        a0, a1 = math.tau * (i + 0.5) / 8, math.tau * (i + 1.5) / 8
        for (y0, r0), (y1, r1) in zip(levels, levels[1:]):
            # a raised tile, open at the back
            low = [corner(r0 - 0.004, a0, y0), corner(r0 - 0.004, a1, y0), corner(r1 - 0.004, a1, y1), corner(r1 - 0.004, a0, y1)]
            middle = sum(low, Vector()) / 4
            out = (low[1] - low[0]).cross(low[2] - low[0]).normalized()
            out = out if out.dot(middle) > 0 else -out
            high = [middle + (p - middle) * 0.76 + out * 0.0055 for p in low]
            low = [middle + (p - middle) * 0.92 for p in low]
            faces = [(4, 5, 6, 7)] + [(k, (k + 1) % 4, 4 + (k + 1) % 4, 4 + k) for k in range(4)]
            m.add(low + high, faces, shade(OLIVE, 0.06), "", jitter=0.07)
    # the fuse, the lever down the side and the ring
    m.loft([[corner(r, math.tau * i / 6, y) for i in range(6)] for y, r in ((0.040, 0.016), (0.050, 0.014), (0.072, 0.014))],
           STEEL, "")
    m.box((0, 0.074, 0.002), (0.024, 0.010, 0.040), GUNMETAL, "")
    m.ribbon([(0, 0.080, -0.022), (0, 0.080, 0.018), (0, 0.052, 0.037), (0, 0.010, 0.048), (0, -0.030, 0.046)],
             [(0, 1, 0), (0, 1, 0.4), (0, 0.5, 1), (0, 0, 1), (0, 0, 1)], 0.015, 0.0022, shade(OLIVE, -0.12), "")
    m.hoop(Vector((0.021, 0.050, 0.010)), 0.018, 0.0032, "x", shade(STEEL, 0.15))
    m.tube([(-0.020, 0.069, 0.010), (0.023, 0.069, 0.010)], 0.0028, STEEL, "", 5)
    return m


def knife():
    m = Drawn((1950, 1196), 0.00058)
    leather = rgb("8c4f30")
    grip = [(1836, 25)]
    for i in range(5):
        px = 1840 + i * 44
        r = (28, 32, 33, 31, 29)[i]
        grip += [(px, r), (px + 36, r), (px + 40, r - 7)]
    m.turned(grip, 1196, [leather] + [c for _ in range(5) for c in (leather, shade(leather, -0.45), shade(leather, -0.45))], 8)
    m.turned([(1812, 24), (1820, 33), (1834, 33), (1840, 26)], 1196, GUNMETAL, 8)
    m.slab([(2058, 1138), (2068, 1130), (2074, 1138), (2074, 1252), (2068, 1260), (2058, 1252)], 0.030, GUNMETAL, 0.004)
    # the blade: a flat spine, a thin edge, a clipped point
    blade = lambda px, spine, edge: [m.at(px, spine, -0.0042), m.at(px, spine, 0.0042), m.at(px, spine * 0.45 + edge * 0.55, 0.0050),
                                     m.at(px, edge, 0.0006), m.at(px, edge, -0.0006), m.at(px, spine * 0.45 + edge * 0.55, -0.0050)]
    bright = shade(STEEL, 0.22)
    m.loft([blade(2070, 1163, 1228), blade(2250, 1163, 1228), blade(2330, 1172, 1222), blade(2385, 1176, 1201),
            blade(2416, 1177, 1180)], bright, "", jitter=0.06)
    m.mark([(2114, 1175), (2226, 1175), (2234, 1182), (2226, 1189), (2114, 1189), (2108, 1182)], 0.0050, shade(STEEL, -0.3))
    return m


def main():
    for build in (semi_rifle, sniper_rifle, shotgun, pistol, revolver, medium_machine_gun, medium_machine_gun_tripod,
                  rocket_launcher, rocket, grenade, knife):
        write_glb(os.path.join(OUT, build.__name__ + ".glb"), build.__name__, low_poly_faces(build()))


if __name__ == "__main__":
    main()
