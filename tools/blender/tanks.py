"""Builds the four tanks from their sheets in docs/references: medium_tank, enemy_medium_tank, heavy_tank, enemy_heavy_tank.

    blender -b --python-exit-code 1 -P tools/blender/tanks.py

All numbers are in hundreds of pixels of the 2576 px wide sheets, measured from the ground and from the middle of the
hull, so any of them can be checked on the picture; save() scales the tank to metres. +x is the tank's right side.
Bones: hull, turret (turns around y), barrel (pitches around x, recoils along z), wheel_l_0.., wheel_r_0.. (spin around x).
"""
import math
import os
import sys
from contextlib import contextmanager

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

from shapes import Model, Part, _normal, _sphere, low_poly_faces, rgb, rotation, shade, write_glb  # noqa: E402
from soldier import CANVAS, GUNMETAL, LEATHER, OUT, STEEL  # noqa: E402

OLIVE = rgb("676d4b")
OLIVE_DEEP = rgb("5e664a")
SLATE = rgb("596670")
SLATE_DEEP = rgb("535f69")
TIRE = rgb("454442")
TRACK = rgb("3f3e3b")
TRACK_BROWN = rgb("433c36")
SPARE = rgb("433b35")
RUST = rgb("5c4437")
SOOT = rgb("47433f")
TARP = rgb("625850")
TARP_BROWN = rgb("66523f")
GLASS = rgb("4a6288")
LAMP = rgb("e4e0cc")
ROPE = rgb("5c5247")
VOID = rgb("26282a")
WOOD = rgb("6d533c")
SOOT_GREY = rgb("5a5b5d")


class Tank(Model):
    """A model with a few tank builder's tools. Everything goes to the bone named in self.bone."""

    def __init__(self, turret, barrel, main, seed=3):
        super().__init__({"hull": (None, (0, 0, 0)), "turret": ("hull", turret), "barrel": ("turret", barrel)}, seed)
        self.main = main
        self.bone = "hull"

    @contextmanager
    def on(self, bone):
        before, self.bone = self.bone, bone
        yield
        self.bone = before

    @contextmanager
    def placed(self, at, turn=(0, 0, 0)):
        """Parts made inside are moved to at and turned: build them lying on the ground, facing up."""
        start = len(self.parts)
        yield
        m = rotation(turn)
        for part in self.parts[start:]:
            part.verts = [Vector(at) + m @ v for v in part.verts]

    @contextmanager
    def both(self):
        """Parts made inside are for the right side (+x) and get a mirrored copy on the left."""
        start = len(self.parts)
        yield
        for part in self.parts[start:]:
            weights = [{bone.replace("_r_", "_l_"): k for bone, k in w.items()} for w in part.weights]
            self.parts.append(Part([Vector((-v.x, v.y, v.z)) for v in part.verts],
                                   [tuple(reversed(f)) for f in part.faces], part.colors, weights))

    # --- general shapes ---

    def block(self, at, size, color=None, turn=(0, 0, 0), taper=(1, 1), **kw):
        self.box(at, size, color or self.main, self.bone, turn, taper, **kw)

    def slab(self, points, offset, color=None, **kw):
        """A flat polygon pushed along offset."""
        points = [Vector(p) for p in points]
        self.loft([points, [p + Vector(offset) for p in points]], color or self.main, self.bone, **kw)

    def panel(self, x0, x1, z0, z1, y, h, color=None, cut=0.0, bevel=0.03):
        """A plate lying on y, with cut corners."""
        rings = []
        for level, k in ((y - 0.03, 0.0), (y + h, bevel)):
            a, b, c, d = x0 + k, x1 - k, z0 + k, z1 - k
            rings.append([(a + cut, level, c), (b - cut, level, c), (b, level, c + cut), (b, level, d - cut),
                          (b - cut, level, d), (a + cut, level, d), (a, level, d - cut), (a, level, c + cut)]
                         if cut else [(a, level, c), (b, level, c), (b, level, d), (a, level, d)])
        self.loft(rings, color or self.main, self.bone)

    def shell(self, levels, color=None, bottom=None, fold=None):
        """Armour as horizontal outlines: (y, [(x, z) or (x, z, own y), ...]) for the right half, front to back.
        fold: the roof is bent across its fold-th point (a sloping front part and a flat rest)."""
        rings = []
        for y, half in levels:
            half = [(p[0], p[2] if len(p) > 2 else y, p[1]) for p in half]
            rings.append(half + [(-x, h, z) for x, h, z in reversed(half)])
        self.loft(rings, color or self.main, self.bone, bottom=bottom)
        if fold:
            part, n = self.parts[-1], len(rings[0])
            cap = part.faces.pop()
            top = cap if cap[0] < cap[1] else tuple(reversed(cap))
            pieces = [top[:fold + 1] + top[n - 1 - fold:], top[fold:n - fold]]
            part.faces += pieces if cap == top else [tuple(reversed(f)) for f in pieces]
            part.colors += [shade(part.colors[-1], 0.05)]

    def lathe(self, at, axis, profile, colors, sides=8, phase=0.5, cap=None, back=True, front=True, squash=(1, 1)):
        """A turned shape along axis: profile is [(along, radius), ...], colors one per band (or one, or f(band, side))."""
        axis = Vector(axis).normalized()
        u = Vector((0, 1, 0)) if abs(axis.y) < 0.9 else Vector((0, 0, 1))
        v = axis.cross(u).normalized()
        u = v.cross(axis)
        n = sides
        verts = [Vector(at) + axis * a + (u * math.cos(math.tau * (i + phase) / n) * squash[1]
                                          + v * math.sin(math.tau * (i + phase) / n) * squash[0])
                 * (r(i) if callable(r) else r) for a, r in profile for i in range(n)]
        if callable(colors):
            look = colors
        else:
            look = lambda band, _: colors[band] if isinstance(colors, list) else colors
        faces, painted = [], []
        for b in range(len(profile) - 1):
            for i in range(n):
                j = (i + 1) % n
                faces.append((b * n + i, b * n + j, (b + 1) * n + j, (b + 1) * n + i))
                painted.append(look(b, i))
        last = (len(profile) - 1) * n
        faces += [tuple(last + i for i in range(n)), tuple(reversed(range(n)))]
        painted += [cap or look(len(profile) - 2, 0), look(0, 0)]
        self.add(verts, faces, painted, self.bone)
        part = self.parts[-1]  # leave out the ends that nobody can see
        for end, wanted in ((-1, back), (-2 if back else -1, front)):
            if not wanted:
                del part.faces[end], part.colors[end]

    def pipe(self, points, radius, color, sides=6):
        self.tube(points, radius, color, self.bone, sides)

    def spike(self, base, tip, color, bone=None):
        """A pyramid on four points, open at the bottom because that is always buried."""
        self.add(base + [tip], [(3, 2, 1, 0), (0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], color, bone or self.bone)
        del self.parts[-1].faces[0], self.parts[-1].colors[0]

    def rivets(self, points, r=0.05, up=(0, 1, 0), color=None):
        """Little pyramids: four triangles each."""
        up = Vector(up).normalized()
        side = up.cross(Vector((0, 0, 1)) if abs(up.z) < 0.9 else Vector((1, 0, 0))).normalized()
        other = up.cross(side)
        for p in points:
            p = Vector(p)
            base = [p + side * a * r + other * b * r - up * 0.012 for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            self.spike(base, p + up * r * 0.8, color or shade(self.main, 0.12))

    def slats(self, x0, x1, z0, z1, y, count, along="x", color=None, dark=VOID, h=0.07):
        """A grille: a dark opening under ridges running along x or z."""
        self.panel(x0, x1, z0, z1, y, 0.02, dark, bevel=0.0)
        for i in range(count):
            a, b, lo, hi = (x0, x1, z0, z1) if along == "x" else (z0, z1, x0, x1)
            c, w = lo + (hi - lo) * (i + 0.5) / count, (hi - lo) / count * 0.30
            rings = [[(e, y, c - w), (e, y, c + w), (e, y + h, c)] for e in (a, b)]
            if along == "z":
                rings = [[(q, p, e) for e, p, q in ring] for ring in rings]
            self.loft(rings, color or self.main, self.bone)

    def frame(self, x0, x1, z0, z1, y, w=0.08, h=0.08, color=None):
        for x in (x0, x1):
            self.panel(x - w / 2, x + w / 2, z0 - w / 2, z1 + w / 2, y, h, color, bevel=0.015)
        for z in (z0, z1):
            self.panel(x0 + w / 2, x1 - w / 2, z - w / 2, z + w / 2, y, h, color, bevel=0.015)

    # --- running gear, on the right side; call inside both() ---

    def wheel_bone(self, index, at):
        for name, x in (("wheel_l_%d", -1), ("wheel_r_%d", 1)):
            self.bones[name % index] = ("hull", (at[0] * x, at[1], at[2]))
        return self.on("wheel_r_%d" % index)

    def road_wheel(self, index, at, r, width, rim, sides=10, bolts=0, dish=0.12, step=True, hub=True, spokes=0.0):
        """A tyre around a dished steel wheel; spokes: how much every second face differs."""
        w = width / 2
        profile = [(-w, r * 0.97), (w, r), (w, r * 0.83)]
        look = [TIRE, shade(TIRE, 0.06)]
        if step:
            profile.append((w - 0.05, r * 0.78))
            look.append(shade(rim, 0.16))
        dished = len(look)
        profile.append((w - dish, r * 0.34))
        look.append(rim)
        if hub:
            profile.append((w + 0.02, r * 0.27))
            look.append(shade(rim, 0.10))

        def paint(band, i):
            return shade(look[band], spokes * (1 if i % 2 else -1)) if band == dished and spokes else look[band]
        with self.wheel_bone(index, at):
            self.lathe(at, (1, 0, 0), profile, paint, sides, cap=shade(rim, 0.16), back=False)
            for i in range(bolts):
                a = math.tau * i / bolts
                y, z = at[1] + math.cos(a) * r * 0.52, at[2] + math.sin(a) * r * 0.52
                self.rivets([(at[0] + w - dish * 0.62, y, z)], r * 0.075, (1, 0, 0), shade(rim, 0.25))

    def drive_wheel(self, index, at, r, width, rim, teeth=0, spokes=6, dark=VOID, hub=0.30):
        """A sprocket (with teeth) or an idler: a ring with painted gaps between the spokes."""
        w, n = width / 2, 2 * spokes
        ring = shade(rim, 0.10)

        def paint(band, i):
            if band == 0:
                return shade(rim, -0.15)
            return (dark if i % 2 else rim) if band == 2 else ring
        with self.wheel_bone(index, at):
            self.lathe(at, (1, 0, 0), [(-w, r), (w, r), (w, r * 0.77), (w - 0.10, r * hub),
                                       (w + 0.05, r * hub * 0.86)], paint, n, cap=shade(rim, 0.18), back=False)
            for i in range(teeth):
                a = math.tau * i / teeth
                out, along = Vector((0, math.cos(a), math.sin(a))), Vector((0, -math.sin(a), math.cos(a)))
                foot, d = Vector(at) + Vector((w - 0.10, 0, 0)), Vector((0.08, 0, 0))
                self.spike([foot + out * r * 0.93 - along * 0.12 - d, foot + out * r * 0.93 + along * 0.12 - d,
                            foot + out * r * 0.93 + along * 0.12 + d, foot + out * r * 0.93 - along * 0.12 + d],
                           foot + out * (r + 0.08), shade(rim, 0.05))

    def roller(self, index, at, r, width, rim):
        w = width / 2
        with self.wheel_bone(index, at):
            self.lathe(at, (1, 0, 0), [(-w, r), (w, r), (w, r * 0.64)], [TIRE, shade(TIRE, 0.08)], 6,
                       cap=shade(rim, 0.1), back=False)

    def track(self, circles, x0, x1, count, color, pads="bars", thick=0.10, pad=0.08, horns=2, top_pads=True,
              covered=True):
        """A belt around circles [(z, y, radius)], listed from the front wheel along the ground and back over the top.
        pads: "bars" across the belt or "chevrons"; horns: a guide tooth on every horns-th link;
        covered: a mudguard hides the upper run from above.
        Every link has a bone at its first joint ("track_r_0", ...), numbered along the belt: the game rolls the track
        by moving each of them towards the next one."""
        path = _belt(circles)
        joints = _even(path, count)
        links = ["track_r_%d" % i for i in range(count)]
        for i, (p, _) in enumerate(joints):
            self.bones[links[i]] = ("hull", (0, p.y, p.x))
            self.bones[links[i].replace("_r_", "_l_")] = ("hull", (0, p.y, p.x))
        ends = min(c[0] for c in circles), max(c[0] for c in circles)
        ring, faces, colors = [], [], []
        kinds = []
        for i, (p, n) in enumerate(joints):
            z, up = (p.x + joints[(i + 1) % count][0].x) / 2, n.y + joints[(i + 1) % count][1].y
            kinds.append("end" if not ends[0] < z < ends[1] else "top" if up > 0 else "ground")
            q = p + n * thick
            ring += [(x0, p.y, p.x), (x1, p.y, p.x), (x1, q.y, q.x), (x0, q.y, q.x)]
            for a in range(4):
                b, j = (a + 1) % 4, (i + 1) % count
                faces.append((i * 4 + a, i * 4 + b, j * 4 + b, j * 4 + a))
                colors.append(shade(color, -0.30))
        self.add(ring, faces, colors, [{links[i // 4]: 1.0} for i in range(len(ring))], jitter=0)
        belt = self.parts[-1]
        for k in reversed(range(len(faces))):  # nobody sees the side against the hull or the top under the mudguard
            if (k % 4 == 3 and kinds[k // 4] != "end") or (covered and k % 4 == 2 and kinds[k // 4] == "top"):
                del belt.faces[k], belt.colors[k]
        middle = (x0 + x1) / 2
        for i in range(count):
            (p, n), (q, m) = joints[i], joints[(i + 1) % count]
            up = ((n + m) / 2).normalized()
            spot = lambda x, k, h: (x, *(p.lerp(q, k) + up * h).yx)
            if kinds[i] == "top" and not top_pads:
                continue
            if pads == "bars" or kinds[i] == "top":
                rings = [[spot(x0 - 0.02, a, h), spot(x1 + 0.02, a, h), spot(x1 + 0.02, b, h), spot(x0 - 0.02, b, h)]
                         for a, b, h in ((0.10, 0.90, thick * 0.6), (0.24, 0.76, thick + pad))]
                self.loft(rings, shade(color, 0.07), links[i], jitter=0)
                if kinds[i] == "top":  # only the outer end shows
                    part = self.parts[-1]
                    part.faces, part.colors = [part.faces[k] for k in (0, 1, 2)], part.colors[:3]
            else:
                rings = []
                for lo, hi, h in ((-0.02, 0.62, thick * 0.6), (0.10, 0.50, thick + pad)):
                    rings += [spot(x0 - 0.02, lo + 0.30, h), spot(middle, lo, h), spot(x1 + 0.02, lo + 0.30, h),
                              spot(x1 + 0.02, hi + 0.30, h), spot(middle, hi, h), spot(x0 - 0.02, hi + 0.30, h)]
                self.add(rings, [(j, (j + 1) % 6, 6 + (j + 1) % 6, 6 + j) for j in range(6)]
                         + [(6, 7, 10, 11), (7, 8, 9, 10), (5, 4, 1, 0), (4, 3, 2, 1)], shade(color, 0.07), links[i], jitter=0)
            if horns and i % horns == 0 and up.y < -0.5:
                base = [spot(middle - 0.10, 0.25, 0.01), spot(middle + 0.10, 0.25, 0.01), spot(middle + 0.10, 0.75, 0.01),
                        spot(middle - 0.10, 0.75, 0.01)]
                self.spike([Vector(b) for b in base], Vector(spot(middle, 0.5, -0.17)), color, links[i])

    # --- fittings ---

    def fender(self, x0, x1, path, thick=0.07):
        """A mudguard over the track: path [(z, y, depth of the outer lip)]."""
        rings = [[(x0, y, z), (x1, y, z), (x1, y - lip, z), (x1 - 0.06, y - lip, z), (x1 - 0.06, y - thick, z),
                  (x0, y - thick, z)] for z, y, lip in path]
        self.loft(rings, self.main, self.bone, jitter=0.03)
        part = self.parts[-1]
        for i in reversed(range(6, 6 * (len(path) - 2))):  # between the droops nobody sees the inside
            if i % 6 in (3, 5):
                del part.faces[i], part.colors[i]

    def spare_links(self, count, width, length, color=SPARE):
        """Track links bolted flat to armour, side by side along x, around the origin."""
        step = width / count
        for i in range(count):
            x = (i + 0.5) * step - width / 2
            self.block((x, 0.03, 0), (step * 0.90, 0.08, length), color, taper=(0.9, 0.96))
            w, l = step * 0.30, length * 0.42
            self.loft([[(x - w, 0.06, z), (x + w, 0.06, z), (x, 0.16, z * 0.8)] for z in (-l, l)], shade(color, 0.10), self.bone)

    def hatch(self, x, z, y, r, h=0.07, sides=8, handle=True):
        self.lathe((x, y, z), (0, 1, 0), [(-0.02, r), (h, r), (h + 0.03, r * 0.86)], shade(self.main, 0.05), sides,
                   cap=shade(self.main, 0.10))
        if handle:
            self.block((x, y + h + 0.05, z), (r * 0.34, 0.06, r * 0.72), shade(self.main, -0.12), (0, 35, 0))

    def periscope(self, x, z, y, size=0.2, h=0.2):
        self.block((x, y + h / 2, z), (size, h, size), taper=(0.9, 0.75))
        self.block((x, y + h * 0.58, z - size * 0.46), (size * 0.66, h * 0.42, 0.05), GLASS)

    def bump(self, x, z, y, r, h):
        """A round vent or socket."""
        self.lathe((x, y, z), (0, 1, 0), [(-0.02, r), (h * 0.45, r), (h, r * 0.62)], shade(self.main, 0.06), 7)

    def cupola(self, at, profile, band, windows, look=GLASS, size=(0.22, 0.11), sides=8):
        """The commander's lookout: a turned drum with vision slits on the faces of one band."""
        self.lathe(at, (0, 1, 0), profile, shade(self.main, 0.04), sides, cap=shade(self.main, 0.12))
        (y0, r0), (y1, r1) = profile[band], profile[band + 1]
        lean = math.degrees(math.atan2(r0 - r1, y1 - y0))
        for i in range(windows):
            with self.placed(at, (0, 360 * i / windows, 0)):
                self.block((0, (y0 + y1) / 2, -(r0 + r1) / 2 * math.cos(math.pi / sides)), (size[0], size[1], 0.05), look,
                           (lean, 0, 0))

    def shackle(self, x, y, z, out, r=0.12):
        """A towing ring on a bracket; out: -1 at the front, 1 at the back."""
        self.block((x, y + 0.06, z + 0.05 * out), (0.14, 0.18, 0.16), shade(self.main, -0.06))
        self.pipe([(x - r * 0.8, y + 0.04, z + 0.10 * out), (x - r, y - r * 1.3, z + 0.13 * out),
                   (x + r, y - r * 1.3, z + 0.13 * out), (x + r * 0.8, y + 0.04, z + 0.10 * out)], 0.040,
                  shade(self.main, 0.25), 3)

    def headlight(self, x, y, z, r=0.2, stand=0.35):
        self.lathe((x, y, z), (0, 0, -1), [(-0.24, r * 0.45), (-0.06, r), (0.06, r), (0.03, r * 0.82)],
                   [self.main, shade(self.main, 0.08), shade(self.main, 0.15)], 8, cap=LAMP)
        self.pipe([(x, y - stand, z + 0.05), (x, y - r * 0.7, z)], 0.045, shade(self.main, -0.15), 4)

    def ball_gun(self, at, r, length=0.45, lean=0.0):
        """The bow machine gun in its ball."""
        x, y, z = at
        with self.placed(at, (lean, 0, 0)):
            self.lathe((0, 0, 0), (0, 0, -1), [(-0.12, r), (0.08, r * 0.94), (0.26, r * 0.62)],
                       [shade(self.main, -0.05), shade(self.main, 0.06)], 8, cap=shade(self.main, -0.12))
        self.pipe([(x, y, z - 0.2), (x, y, z - 0.26 - length)], 0.055, GUNMETAL, 6)
        self.pipe([(x, y, z - 0.2), (x, y, z - 0.30 - length * 0.4)], 0.085, GUNMETAL, 6)

    def roll(self, x, y, z0, z1, r, color, straps=2, n=4, squash=(1, 1)):
        """A rolled tarpaulin along z, uneven as it should be."""
        points = []
        for i in range(n):
            k = i / (n - 1)
            points.append((k * (z1 - z0), r * (0.94 if i in (0, n - 1) else self.rng.uniform(0.95, 1.05))))
        self.lathe((x, y, z0), (0, 0, 1), points, color, 8, cap=shade(color, -0.2), squash=squash)
        for i in range(straps):
            z = z0 + (z1 - z0) * ((i + 0.5) / straps if straps > 2 else (0.26, 0.74)[i])
            self.strap((x, y, z), (0, 0, 1), r * 1.09, shade(LEATHER, -0.25), squash=squash)

    def strap(self, at, axis, r, color, width=0.10, sides=8, squash=(1, 1)):
        self.lathe(at, axis, [(-width / 2, r), (width / 2, r)], color, sides, back=False, front=False, squash=squash)

    def tool(self, kind, length=1.3):
        """A tool lying along z around the origin, its head towards -z."""
        half = length / 2
        self.pipe([(0, 0.06, -half * 0.7), (0, 0.06, half)], 0.045, WOOD, 4)
        if kind == "shovel":
            self.slab([(-0.13, 0.03, -half * 0.55), (0.13, 0.03, -half * 0.55), (0.17, 0.03, -half), (0, 0.03, -half * 1.3),
                       (-0.17, 0.03, -half)], (0, 0.07, 0), STEEL)
        elif kind == "axe":
            self.block((0.06, 0.06, -half * 0.72), (0.34, 0.08, 0.16), STEEL, taper=(0.9, 0.9))
        else:  # a sledgehammer
            self.block((0, 0.08, -half * 0.76), (0.32, 0.15, 0.15), STEEL)
        for z in (-half * 0.25, half * 0.6):
            self.block((0, 0.07, z), (0.16, 0.11, 0.07), shade(self.main, -0.1))

    def chimney(self, at, up, back, r):
        """An exhaust pipe that goes up and then bends to the back."""
        x, y, z = at
        self.lathe(at, (0, 1, 0.3), [(0, r), (up, r)], GUNMETAL, 6)
        self.lathe((x, y + up * 0.90, z + up * 0.18), (0, 0.6, 0.8),
                   [(-r * 0.6, r * 0.9), (back, r * 1.2), (back - 0.03, r * 0.85)], GUNMETAL, 6, cap=VOID)

    def muzzle_brake(self, y, z, r, length, bore, color, sides=8):
        """Two chambers open to the sides; z is the front end."""
        self.lathe((0, y, z + length), (0, 0, -1), [(-0.16, bore * 1.25), (0, r * 0.98), (length * 0.18, r * 0.92)], color, sides)
        self.block((0, y, z + length * 0.52), (r * 1.55, r * 1.45, 0.07), color)
        self.lathe((0, y, z), (0, 0, -1), [(-length * 0.22, r * 0.92), (-length * 0.05, r * 0.95), (0, r * 0.84),
                                           (-0.01, bore * 0.95), (-0.10, bore * 0.9)],
                   [color, shade(color, 0.05), shade(color, 0.10), VOID], sides, cap=VOID)
        for s in (-1, 1):
            self.block((0, y + s * r * 0.74, z + length * 0.52), (r * 1.1, r * 0.34, length * 0.86), color)

    def muzzle(self, y, z, r, bore, length, color):
        """A plain muzzle with a hole."""
        self.lathe((0, y, z), (0, 0, -1), [(-length, r * 0.96), (0, r), (0, bore), (-0.12, bore * 0.95)],
                   [color, shade(color, 0.10), VOID], 10, cap=VOID)

    # --- output ---

    def save(self, name, scale):
        for part in self.parts:
            part.verts = [v * scale for v in part.verts]
        bones = {bone: (parent, tuple(c * scale for c in at)) for bone, (parent, at) in self.bones.items()}
        faces = []
        groups = [("hull",), ("turret", "barrel")] + [(bone,) for bone in bones if bone.startswith("wheel")]
        groups += [(bone,) for bone in bones if bone not in ("hull", "turret", "barrel") and not bone.startswith(("wheel", "track"))]
        moves_with = lambda p: "hull" if next(iter(p.weights[0])).startswith("track") else next(iter(p.weights[0]))
        for group in groups:  # shadows are baked only from parts that move together
            seen = []
            for bone in group:
                part_faces = Model({})
                part_faces.parts = [p for p in self.parts if moves_with(p) == bone]
                seen += _visible(part_faces.parts)
            together = Model({})
            together.parts = [p for bone in group for p in self.parts if moves_with(p) == bone]
            flat = [(part, color) for part in together.parts for color in part.colors]
            for (points, colors, weights), (_, color), keep in zip(low_poly_faces(together), flat, seen):
                if keep:  # a corner's shadow would smear over a whole big face, so big faces get less of it
                    k = min(1.0, 0.24 / max((a - b).length for a in points for b in points))
                    k *= 0.4 if len(points) > 4 else 1.0
                    colors = [tuple(c + (d - c) * k for c, d in zip(color, corner)) for corner in colors]
                    if len(points) == 4 and k < 0.5:  # large plates get the hand-cut look of the sheets
                        for corners in ((0, 1, 2), (0, 2, 3)):
                            tint = self.rng.uniform(-0.025, 0.025)
                            faces.append(tuple([row[i] if row is not colors else shade(row[i], tint) for i in corners]
                                               for row in (points, colors, weights)))
                    else:
                        faces.append((points, colors, weights))
        write_glb(os.path.join(OUT, name + ".glb"), name, faces, bones)


def _visible(parts):
    """For every face: can it be seen at all, or is it buried in other parts of the same bone?"""
    verts, faces = [], []
    for part in parts:
        faces += [tuple(len(verts) + i for i in f) for f in part.faces]
        verts += part.verts
    tree = BVHTree.FromPolygons(verts, faces)
    rays = _sphere(120)

    def open_at(p, normal):
        return any(ray.dot(normal) > 0.03 and tree.ray_cast(p, ray)[0] is None for ray in rays)
    out = []
    for face in faces:
        points = [verts[i] for i in face]
        normal, middle = _normal(points), sum(points, Vector()) / len(points)
        spots = [middle] + [p.lerp(middle, k) for p in points for k in (0.04, 0.5)]
        spots += [((a + b) / 2).lerp(middle, 0.04) for a, b in zip(points, points[1:] + points[:1])]
        out.append(any(open_at(p + normal * 0.0015, normal) for p in spots))
    return out


def _belt(circles):
    """The closed line (z, y) of a belt around circles, anticlockwise, with its top slightly hanging."""
    out = []
    count = len(circles)
    touch = []
    for i in range(count):
        (z0, y0, r0), (z1, y1, r1) = circles[i], circles[(i + 1) % count]
        d = Vector((z1 - z0, y1 - y0))
        e = d.normalized()
        a = (r0 - r1) / d.length
        n = e * a + Vector((e.y, -e.x)) * math.sqrt(1 - a * a)
        touch.append((Vector((z0, y0)) + n * r0, Vector((z1, y1)) + n * r1, n))
    for i, (start, end, n) in enumerate(touch):
        out.append(start)
        if n.y > 0.8 and (end - start).length > 0.8:
            for k in (0.25, 0.5, 0.75):
                out.append(start.lerp(end, k) - Vector((0, 4 * k * (1 - k) * 0.035 * (end - start).length)))
        out.append(end)
        z, y, r = circles[(i + 1) % count]
        after = touch[(i + 1) % count][2]
        a0 = math.atan2(n.y, n.x)
        turn = (math.atan2(after.y, after.x) - a0) % math.tau
        if turn < 1.5 * math.pi:
            steps = int(turn / 0.2)
            out += [Vector((z + r * math.cos(a0 + turn * k / (steps + 1)), y + r * math.sin(a0 + turn * k / (steps + 1))))
                    for k in range(1, steps + 1)]
    return out


def _even(path, count):
    """count points evenly along the closed path, each with the outward direction."""
    path = [p for p, q in zip(path, path[1:] + path[:1]) if (p - q).length > 1e-4]
    lengths = [(q - p).length for p, q in zip(path, path[1:] + path[:1])]
    total = sum(lengths)

    def at(s):
        s %= total
        for i, d in enumerate(lengths):
            if s <= d:
                return path[i].lerp(path[(i + 1) % len(path)], s / d)
            s -= d
        return path[0]
    out = []
    for i in range(count):
        s = total * i / count
        d = (at(s + 0.08) - at(s - 0.08)).normalized()
        out.append((at(s), Vector((d.y, -d.x))))
    return out


# --- the tanks --------------------------------------------------------------------------------------------


def medium_tank():
    """Rounded and friendly, with a big cast turret, bedrolls and two chimneys."""
    t = Tank((0, 3.66, -0.10), (0, 4.55, -1.75), OLIVE)
    green = t.main
    dark = shade(green, -0.35)
    with t.both():
        wheels = [(-4.13, 1.60, 0.76)] + [(z, 0.92, 0.72) for z in (-2.65, -0.92, 0.82, 2.57)] + [(4.08, 1.57, 0.72)]
        t.drive_wheel(0, (2.38, 1.60, -4.13), 0.76, 0.70, shade(STEEL, -0.22), teeth=12, spokes=6)
        for i in range(4):
            t.road_wheel(1 + i, (2.38, 0.92, wheels[1 + i][0]), 0.72, 0.74, green, 10, bolts=5)
        t.drive_wheel(5, (2.38, 1.57, 4.08), 0.70, 0.70, shade(STEEL, -0.22), spokes=7)
        rollers = [(1.71, 2.02, 0.31), (-1.79, 2.02, 0.31)]
        for i, (z, y, r) in enumerate(rollers):
            t.roller(6 + i, (2.38, y, z), r, 0.60, green)
        t.track(wheels + rollers, 1.80, 2.93, 36, TRACK, "chevrons")
        # suspension arms behind the wheels
        for z in (-1.79, -0.05, 1.70):
            t.lathe((1.7, 1.18, z), (1, 0, 0), [(0, 0.20), (0.32, 0.17)], shade(green, -0.1), 6, back=False)
        t.fender(1.70, 2.96, [(-5.08, 2.26, 0.10), (-4.65, 2.76, 0.12), (0, 2.76, 0.12), (4.60, 2.76, 0.12),
                              (5.12, 2.24, 0.10)])
        t.slab([(1.70, 2.30, -5.02), (1.70, 2.74, -4.62), (1.70, 2.74, -3.50), (1.70, 2.20, -4.50)], (0.05, 0, 0))
        for z in (-2.55, 2.10, 4.15):
            t.block((2.42, 2.78, z), (1.02, 0.05, 0.07), shade(green, 0.08))
        t.block((1.54, 1.55, -4.42), (0.50, 1.25, 0.62), None, taper=(1, 0.8))
        t.block((1.54, 1.55, 4.55), (0.50, 1.15, 0.50), None, taper=(1, 0.8))
        t.headlight(2.08, 3.16, -3.90, 0.23, 0.40)
        t.shackle(1.04, 1.70, -4.52, -1)
        t.shackle(1.04, 1.70, 4.66, 1)
        # mufflers on the back of the mudguards
        t.lathe((2.28, 3.12, 2.55), (0, 0, 1), [(-0.10, 0.17), (0, 0.31), (1.50, 0.31), (1.60, 0.17)], SOOT_GREY, 8)
        for z in (2.85, 3.75):
            t.strap((2.28, 3.12, z), (0, 0, 1), 0.34, shade(SOOT_GREY, 0.14))
        t.pipe([(1.70, 3.20, 2.20), (2.18, 3.22, 2.22), (2.28, 3.14, 2.55)], 0.12, SOOT_GREY, 6)
        t.pipe([(2.28, 3.12, 4.10), (2.30, 3.12, 4.40)], [0.13, 0.15], shade(SOOT_GREY, -0.1), 6)
        # chimneys
        t.lathe((1.05, 2.62, 4.72), (0, 1, 0.42), [(0, 0.20), (0.12, 0.27), (0.52, 0.27), (0.62, 0.16)], RUST, 8)
        t.chimney((1.05, 3.12, 4.94), 0.30, 0.34, 0.13)
        t.block((1.05, 2.75, 4.70), (0.72, 0.55, 0.10), shade(green, -0.06), (8, 0, 0))
        for z in (-2.72,):
            t.block((2.14, 3.20, z), (0.24, 0.24, 0.24), shade(green, 0.06), (30, 45, 20))
    # hull: the lower box, then the sloping upper body
    side = [(-4.15, 0.85), (-4.55, 1.35), (-4.55, 2.28), (-3.45, 2.92), (4.70, 2.92), (4.72, 1.30), (4.30, 0.88)]
    t.loft([[(x, y, z) for z, y in side] for x in (-1.72, 1.72)], green, "hull")
    t.shell([(2.72, [(1.62, -3.58), (2.45, -2.85), (2.45, 1.70), (1.74, 2.15), (1.74, 4.74)]),
             (3.62, [(1.45, -2.95), (2.05, -2.42), (2.05, 1.62), (1.62, 2.00), (1.62, 4.32, 3.46)])])
    front = (31, 0, 0)
    nose = (0, 0.86, -0.50)
    t.rivets([(x, 2.36, -4.41) for x in (-1.4, -0.9, -0.4, 0.4, 0.9, 1.4)]
             + [(x, 2.80, -3.66) for x in (-1.4, -0.5, 0.0, 0.5, 1.4)], 0.055, nose)
    t.rivets([(x, 1.98, -4.55) for x in (-1.0, -0.5, 0, 0.5, 1.0)], 0.055, (0, 0, -1))
    t.rivets([(x, 3.46, -3.05) for x in (-1.3, -0.45, 0.1, 1.42)], 0.055, (0, 0.5, -0.86))
    t.ball_gun((0.98, 3.18, -3.32), 0.43, 0.50, 25)
    with t.placed((-0.90, 3.22, -3.24), front):  # driver's visor
        t.block((0, 0, -0.05), (0.92, 0.52, 0.22), shade(green, 0.05), taper=(0.9, 0.8))
        t.block((0, -0.02, -0.16), (0.62, 0.13, 0.06), VOID)
        t.block((0, 0.27, -0.06), (1.02, 0.09, 0.26), shade(green, 0.10))
    t.block((-0.95, 2.47, -4.30), (0.34, 0.26, 0.20), shade(green, -0.05), (59, 0, 0))
    for x in (-0.95, 0.75):
        t.periscope(x, -2.62, 3.60, 0.36, 0.13)
    # engine deck and the back plate
    with t.placed((0, 3.62, 2.0), (3.9, 0, 0)):
        back = (0, 0, 1)
        for x in (-1, 1):
            a, b = sorted((0.16 * x, 1.18 * x))
            t.slats(a, b, 0.42, 1.22, 0.0, 6, "x", shade(green, 0.03))
            t.frame(a, b, 0.42, 1.22, 0.0, 0.09, 0.06)
            t.panel(a, b, 1.40, 2.16, 0.0, 0.06, shade(green, 0.06))
            t.rivets([(x * 1.42, 0.0, z) for z in (0.25, 0.80, 1.40, 2.0)], 0.055)
    t.block((0, 1.95, 4.74), (1.55, 0.78, 0.08), shade(green, 0.05))
    for x in (-0.6, 0.6):
        t.block((x, 2.36, 4.78), (0.16, 0.10, 0.10), dark)
    t.rivets([(x, 2.70, 4.74) for x in (-1.55, -0.5, 0, 0.5, 1.55)], 0.055, (0, 0, 1))
    # luggage: a bag and a roll on each side, not quite alike; a spade on the left
    t.roll(2.62, 3.10, -0.15, 1.62, 0.33, TARP)
    t.roll(-2.62, 3.10, -0.15, 1.62, 0.33, shade(CANVAS, -0.25))
    t.block((2.62, 3.08, -1.32), (0.56, 0.62, 1.22), shade(CANVAS, -0.22), taper=(0.86, 0.94))
    t.block((2.62, 3.36, -1.32), (0.60, 0.12, 1.26), shade(CANVAS, -0.14), taper=(0.9, 0.95))
    for z in (-1.68, -0.96):
        t.block((2.62, 3.10, z), (0.62, 0.66, 0.10), shade(LEATHER, -0.25), taper=(0.86, 1))
    with t.placed((-2.28, 3.16, -1.30), (66, -90, 0)):
        with t.placed((0, 0.02, 0), (0, 90, 0)):
            t.tool("shovel", 1.55)

    with t.on("turret"):
        t.lathe((0, 3.58, -0.10), (0, 1, 0), [(0, 1.80), (0.25, 1.80)], dark, 12)
        t.shell([(3.74, [(1.05, -1.80), (1.72, -1.15), (2.00, -0.10), (1.75, 0.95), (1.10, 1.66)]),
                 (4.00, [(1.18, -2.02), (1.85, -1.28), (2.12, -0.05), (1.84, 1.30), (1.12, 2.46)]),
                 (5.08, [(1.02, -1.60), (1.60, -1.08), (1.84, 0.0), (1.55, 1.28), (0.98, 2.32)]),
                 (5.45, [(0.80, -0.95), (1.25, -0.72), (1.48, 0.02), (1.20, 1.05), (0.72, 1.88)])], bottom=dark)
        t.cupola((0.72, 5.40, 0.48), [(0, 0.88), (0.16, 0.86), (0.48, 0.66), (0.56, 0.62), (0.64, 0.36)], 1, 8,
                 size=(0.36, 0.17))
        t.pipe([(0.56, 5.98, 0.20), (0.58, 6.13, 0.25), (0.86, 6.13, 0.25), (0.88, 5.98, 0.20)], 0.035, green, 4)
        t.pipe([(0.42, 5.94, 1.05), (1.02, 5.94, 1.05)], 0.09, shade(green, 0.08), 6)
        t.periscope(-0.92, -0.62, 5.42, 0.32, 0.42)
        for x, z, r in ((0.84, -0.72, 0.24), (-0.70, 0.0, 0.26), (-0.55, 1.55, 0.21)):
            t.bump(x, z, 5.42, r, 0.16)
        t.hatch(-0.78, 0.72, 5.43, 0.40, 0.06, handle=False)
        for z in (0.46, 0.98):
            t.block((-0.78, 5.52, z), (0.34, 0.07, 0.08), shade(green, -0.08))
        with t.both():
            with t.placed((1.90, 4.62, 0.62), (76, 102, 0)):  # pistol port
                t.panel(-0.32, 0.32, -0.30, 0.30, 0.0, 0.10, shade(green, 0.06), 0.08)
                t.block((0, 0.10, -0.10), (0.34, 0.05, 0.10), GLASS)
            for x, y, z, yaw in ((1.62, 5.02, -1.02, -45), (0.72, 4.95, 2.36, 0), (1.70, 5.00, 0.95, 60)):
                t.block((x, y, z), (0.08, 0.22, 0.14), shade(green, 0.10), (0, yaw, 0))
    with t.on("barrel"):
        ring = lambda x, r, dz=0.0: [(x, 4.55 + r * math.cos(math.tau * (i + 0.5) / 10) * 0.92,
                                      -1.75 + dz - r * math.sin(math.tau * (i + 0.5) / 10)) for i in range(10)]
        t.loft([ring(-1.18, 0.44, 0.1), ring(-0.98, 0.64), ring(0.98, 0.64), ring(1.18, 0.44, 0.1)], shade(green, 0.03),
               "barrel")
        t.lathe((0, 4.55, -1.75), (0, 0, -1), [(0.3, 0.62), (0.72, 0.52), (0.80, 0.36), (1.28, 0.32)], shade(green, 0.06), 8)
        t.lathe((0, 4.55, -3.0), (0, 0, -1), [(-0.1, 0.24), (0.78, 0.23)], green, 8)
        t.lathe((0, 4.55, -3.75), (0, 0, -1), [(0, 0.18), (0.85, 0.17)], GUNMETAL, 8)
        t.muzzle(4.55, -5.10, 0.25, 0.165, 0.55, shade(GUNMETAL, 0.05))
        for x in (0.70, -0.72):
            t.pipe([(x, 4.60, -2.25), (x, 4.60, -2.62)], 0.065, GUNMETAL, 6)
    return t


def enemy_medium_tank():
    """Angular and neat: side skirts, spare wheels, a long gun and a bin behind the turret."""
    t = Tank((0, 3.52, 0.25), (0, 4.20, -1.45), SLATE)
    grey = t.main
    dark = shade(grey, -0.40)
    with t.both():
        t.drive_wheel(0, (2.54, 1.42, -4.67), 0.72, 0.56, grey, teeth=12, spokes=6)
        wheels = [(-4.67, 1.42, 0.72)]
        for i in range(8):
            wheels.append((-3.55 + i * 0.994, 0.58, 0.44))
            t.road_wheel(1 + i, (2.54, 0.58, wheels[-1][0]), 0.44, 0.66, grey, 8, dish=0.10, step=False, hub=False,
                         spokes=0.07)
        t.drive_wheel(9, (2.54, 1.24, 4.81), 0.66, 0.50, grey, spokes=7, hub=0.24)
        wheels.append((4.81, 1.24, 0.66))
        rollers = [(z, 1.96, 0.22) for z in (2.8, 0.9, -1.02, -2.84)]
        for i, (z, y, r) in enumerate(rollers[2:]):  # the skirt hides the others
            t.roller(10 + i, (2.54, y, z), r, 0.50, grey)
        t.track(wheels + rollers, 2.08, 3.00, 36, TRACK_BROWN, "bars", 0.07, 0.08)
        t.fender(1.95, 3.04, [(-5.68, 1.92, 0.08), (-5.20, 2.54, 0.10), (0, 2.62, 0.10), (4.90, 2.62, 0.10),
                              (5.84, 1.96, 0.08)])
        t.slab([(1.98, 1.95, -5.62), (1.98, 2.52, -5.18), (1.98, 2.60, -3.40), (1.98, 1.90, -5.10)], (0.05, 0, 0))
        for z in (-4.0, -2.6, 2.05, 4.85):
            t.block((2.50, 2.64, z), (0.98, 0.05, 0.06), shade(grey, 0.10))
        t.rivets([(2.2, 2.46, -5.27), (2.84, 2.46, -5.27), (2.2, 2.42, 5.18), (2.84, 2.42, 5.18)], 0.05, (0, 1, -0.3))
        # skirts: three plates on brackets
        for z0, z1, low0, low1 in ((-0.82, 1.09, 1.03, 1.03), (1.13, 3.02, 1.03, 1.03), (3.06, 4.83, 1.03, 1.38)):
            t.slab([(3.14, 2.62, z0), (3.14, 2.62, z1), (3.14, low1, z1), (3.14, low0 if low1 == low0 else 1.08, z0 + 0.9),
                    (3.14, low0, z0)], (0.05, 0, 0), shade(grey, 0.05))
            t.block((3.10, 2.60, (z0 + z1) / 2), (0.20, 0.08, 0.90), shade(grey, -0.15))
            t.block((3.20, 2.06, (z0 + z1) / 2), (0.06, 0.12, 0.15), shade(grey, -0.12))
        t.shackle(1.50, 1.66, -5.16, -1, 0.11)
        # transmission hatches
        with t.placed((1.42, 2.30, -4.40), (-19.0, 0, 0)):
            t.panel(-0.36, 0.36, -0.55, 0.50, 0.0, 0.06, shade(grey, 0.05), 0.10)
            t.block((0, 0.10, 0.14), (0.22, 0.18, 0.28), shade(grey, 0.12), taper=(0.7, 0.6))
            t.block((0, 0.08, -0.44), (0.26, 0.06, 0.12), dark)
        # roof hatches of the driver and the radio operator, engine grilles, towing eyes
        t.panel(0.62, 1.52, -3.10, -2.22, 3.47, 0.06, shade(grey, 0.05), 0.12)
        for x in (0.80, 1.34):
            t.block((x, 3.55, -3.04), (0.20, 0.08, 0.14), dark)
        t.slats(0.55, 1.40, 2.62, 3.72, 3.42, 6, "z", shade(grey, 0.02), h=0.08)
        t.frame(0.55, 1.40, 2.62, 3.72, 3.41, 0.10, 0.09)
        for z in (2.7, 3.6):
            t.block((1.86, 3.45, z), (0.16, 0.07, 0.20), dark)
        # splinter guards around the turret ring
        for (x0, z0), (x1, z1) in (((0.70, -2.02), (1.55, -1.70)), ((1.55, -1.70), (2.04, -0.95))):
            run = Vector((x1 - x0, 0, z1 - z0))
            t.block(((x0 + x1) / 2, 3.50, (z0 + z1) / 2), (0.07, 0.12, run.length), shade(grey, 0.10),
                    (0, math.degrees(math.atan2(run.x, run.z)), 0))
        # air intakes on the side of the engine
        with t.placed((2.02, 2.90, 3.35), (90, 90, 0)):
            t.slats(-1.35, 1.35, -0.18, 0.18, 0.0, 2, "x", grey)
        with t.placed((2.05, 3.26, 3.3), (90, 90, 0)):
            t.pipe([(-1.1, 0.06, 0), (1.1, 0.06, 0)], 0.055, WOOD, 4)
            for x in (-0.7, 0.8):
                t.block((x, 0.05, 0), (0.12, 0.16, 0.16), dark)
    side = [(-4.55, 0.72), (-5.10, 1.25), (-5.26, 2.00), (-3.45, 2.64), (4.86, 2.64), (4.95, 1.60), (4.45, 0.72)]
    t.loft([[(x, y, z) for z, y in side] for x in (-2.02, 2.02)], grey, "hull")
    t.shell([(2.58, [(1.76, -3.64), (2.16, -1.95), (2.16, 1.85), (2.02, 1.95), (2.02, 4.90)]),
             (3.47, [(1.70, -3.34), (2.12, -1.85), (2.12, 1.85), (1.98, 1.95), (1.98, 4.52, 3.40)])])
    t.ball_gun((1.22, 3.05, -3.46), 0.36, 0.42, 15)
    with t.placed((-0.80, 3.05, -3.48), (18, 0, 0)):  # driver's visor with a brow
        t.block((0, 0, -0.03), (0.84, 0.30, 0.20), shade(grey, 0.05))
        t.block((0, -0.03, -0.13), (0.62, 0.10, 0.05), VOID)
        t.block((0, 0.18, -0.10), (1.02, 0.09, 0.34), shade(grey, 0.12), taper=(0.92, 0.8))
    with t.placed((0, 2.36, -4.18), (-19.0, 0, 0)):
        t.spare_links(6, 1.62, 0.62)
    with t.placed((0, 1.60, -5.20), (-78, 0, 0)):
        t.spare_links(8, 2.20, 0.66)
    t.headlight(-2.35, 3.02, -3.90, 0.18, 0.40)
    t.lathe((-2.62, 2.62, -4.10), (0, 1, 0), [(0, 0.05), (0.18, 0.06), (0.20, 0.16), (0.32, 0.10)], grey, 7)
    # left mudguard: two spare wheels in a rack, a box of cartridges, a hammer
    t.block((-2.40, 2.88, 0.10), (0.50, 0.46, 2.10), shade(grey, -0.10))
    for z in (-0.95, 1.12):
        t.block((-2.42, 3.02, z), (0.54, 0.76, 0.07), shade(grey, 0.08))
    for z in (-0.42, 0.60):
        t.lathe((-2.42, 3.10, z), (-1, 0, 0), [(-0.22, 0.46), (0.22, 0.46), (0.22, 0.36), (0.12, 0.15), (0.20, 0.12)],
                [TIRE, shade(TIRE, 0.06), grey, shade(grey, 0.10)], 10, cap=shade(grey, 0.16))
    t.block((-2.45, 2.90, -1.92), (0.46, 0.50, 0.56), WOOD, taper=(0.95, 0.95))
    for z in (-2.08, -1.76):
        t.block((-2.45, 2.91, z), (0.48, 0.52, 0.06), dark)
    with t.placed((-2.52, 2.65, -2.85), (0, 12, 0)):
        t.tool("hammer", 1.1)
    # right mudguard: a spade, an axe and a long bin
    with t.placed((2.45, 2.65, -3.05), (0, 184, 0)):
        t.tool("shovel", 1.7)
    with t.placed((2.72, 2.65, -1.55), (0, 6, 0)):
        t.tool("axe", 1.1)
    t.block((2.48, 2.86, 0.55), (0.50, 0.46, 2.3), shade(grey, 0.03), taper=(0.9, 0.98))
    for z in (-0.2, 1.3):
        t.block((2.72, 2.98, z), (0.06, 0.16, 0.12), dark)
    # engine deck lids and the back: a muffler and a towing rope in a figure of eight
    t.panel(-0.32, 0.32, 2.60, 3.10, 3.42, 0.05, shade(grey, 0.05))
    t.panel(-0.32, 0.32, 3.35, 4.30, 3.40, 0.05, shade(grey, 0.05), 0.08)
    t.lathe((-0.80, 2.42, 5.22), (1, 0, 0), [(-0.05, 0.24), (0.02, 0.33), (2.40, 0.33), (2.47, 0.24)], SOOT, 9)
    for x in (-0.45, 1.35):
        t.strap((x, 2.42, 5.22), (1, 0, 0), 0.36, grey, sides=9)
        t.block((x, 2.20, 5.00), (0.16, 0.20, 0.30), dark)
    t.chimney((0.40, 2.68, 5.24), 0.26, 0.24, 0.10)
    eight = []
    for i in range(14):
        a = math.tau * i / 14
        y = 3.04 + math.sin(2 * a) * 0.21
        eight.append((math.cos(a) * 1.75, y, 4.93 - (y - 2.6) * 0.38 + (0.05 if i == 7 else 0)))
    t.pipe(eight + eight[:1], 0.05, ROPE, 3)
    for x in (-1.15, 1.15):
        t.block((x, 3.05, 4.80), (0.12, 0.56, 0.10), shade(grey, 0.08), (-21, 0, 0))
    t.block((0, 1.45, 4.92), (1.50, 0.42, 0.14), shade(grey, 0.05))
    t.block((0, 1.45, 5.02), (0.30, 0.26, 0.20), dark)
    with t.both():
        t.lathe((1.72, 1.55, 4.86), (0, 0, 1), [(0, 0.17), (0.22, 0.17), (0.34, 0.09)], shade(grey, 0.05), 7)

    with t.on("turret"):
        t.lathe((0, 3.44, 0.25), (0, 1, 0), [(0, 1.72), (0.22, 1.72)], dark, 12)
        t.shell([(3.60, [(1.52, -1.62), (2.05, -0.25), (2.02, 1.20), (1.15, 2.28)]),
                 (3.78, [(1.55, -1.74), (2.05, -0.28), (2.00, 1.22), (1.12, 2.28)]),
                 (4.72, [(1.22, -1.44, 4.66), (1.50, 0.08, 4.88), (1.42, 1.08, 4.88), (0.80, 1.82, 4.88)]),
                 (4.94, [(1.10, -1.30, 4.74), (1.36, 0.08), (1.28, 1.00), (0.72, 1.68)])], bottom=dark, fold=1)
        t.cupola((0, 4.90, 1.12), [(0, 0.76), (0.16, 0.82), (0.46, 0.82), (0.62, 0.66), (0.62, 0.54), (0.66, 0.50)], 1, 5,
                 VOID, (0.42, 0.10), 10)
        for x, z in ((-0.16, 0.72), (0.16, 0.72), (0, 1.50)):
            t.block((x, 5.58, z), (0.12, 0.06, 0.18), shade(grey, -0.10))
        t.hatch(0.36, -0.42, 4.90, 0.28, 0.07, 6, handle=False)
        for x in (-1, 1):
            t.bump(0.82 * x, 0.30, 4.90, 0.22, 0.10)
        # the bin on the back, bent around the turret
        bin_half = [(0.98, 1.55), (1.06, 2.35), (0.95, 2.95), (0.45, 3.28)]
        t.shell([(3.84, bin_half), (4.74, bin_half)], shade(grey, -0.07))
        lid = [(1.02, 1.50), (1.10, 2.35), (0.99, 2.99), (0.47, 3.33)]
        t.shell([(4.72, lid), (4.84, [(x * 0.99, z) for x, z in lid])], shade(grey, 0.09))
        for x in (-0.62, 0, 0.62):
            t.block((x, 4.86, 2.42), (0.14, 0.05, 0.22), shade(grey, -0.12))
        with t.both():
            # side doors with two flaps, front vision blocks, lifting hooks
            with t.placed((1.74, 4.24, 0.62), (66, 93, 0)):
                t.panel(-0.56, 0.56, -0.50, 0.46, 0.0, 0.07, shade(grey, 0.06), 0.10)
                t.block((0, 0.08, 0), (0.03, 0.03, 0.88), dark)
                for x in (-0.26, 0.26):
                    t.block((x, 0.10, -0.02), (0.30, 0.10, 0.28), shade(grey, 0.14), taper=(0.6, 0.6))
                    t.block((x * 2.1, 0.08, 0), (0.09, 0.08, 0.80), dark)
            with t.placed((1.66, 4.25, -0.72), (62, 72, 0)):
                t.block((0, 0.06, 0), (0.56, 0.12, 0.34), shade(grey, 0.10), taper=(0.7, 0.6))
            t.block((1.27, 4.62, -1.22), (0.08, 0.16, 0.18), shade(grey, 0.12), (0, -30, 0))
            with t.placed((1.15, 4.24, -1.62), (-75, 0, 0)):
                t.lathe((0, 0, 0), (0, 1, 0), [(-0.05, 0.19), (0.05, 0.19), (0.14, 0.11)], shade(grey, 0.10), 6)
    with t.on("barrel"):
        t.block((0, 4.18, -1.72), (1.60, 0.88, 0.52), shade(grey, 0.03))
        t.block((0, 4.18, -2.02), (1.42, 0.74, 0.12), shade(grey, 0.09))
        t.lathe((0, 4.20, -2.0), (0, 0, -1), [(0, 0.44), (0.18, 0.38), (0.74, 0.36), (0.80, 0.30)], shade(grey, 0.06), 6,
                squash=(1.05, 0.88))
        t.lathe((0, 4.20, -2.7), (0, 0, -1), [(0, 0.21), (0.98, 0.21), (1.04, 0.17)], grey, 8)
        t.lathe((0, 4.20, -3.7), (0, 0, -1), [(0, 0.145), (3.0, 0.125)], shade(grey, -0.04), 8)
        t.muzzle_brake(4.20, -7.55, 0.225, 0.82, 0.13, GUNMETAL)
        t.pipe([(0.70, 4.24, -1.95), (0.70, 4.24, -2.30)], 0.07, GUNMETAL, 6)
        t.rivets([(x, y, -2.08) for x in (-0.6, 0.6) for y in (3.92,)], 0.05, (0, 0, -1))
    return t


def heavy_tank():
    """The big one of ours: a cast turret like a river pebble, a machine gun on the roof, boxes and rolls all around."""
    t = Tank((0, 3.18, -0.25), (0, 3.90, -1.90), OLIVE_DEEP, seed=5)
    green = t.main
    dark = shade(green, -0.38)
    with t.both():
        wheels = [(-4.42, 1.52, 0.62)] + [(-3.32 + i * 1.334, 0.76, 0.60) for i in range(6)] + [(4.48, 1.48, 0.62)]
        t.road_wheel(0, (2.55, 1.52, -4.42), 0.62, 0.80, green, 10, dish=0.2, step=False)
        for i in range(6):
            t.road_wheel(1 + i, (2.55, 0.76, wheels[1 + i][0]), 0.60, 0.84, green, 9, dish=0.2, step=False,
                         spokes=0.05)
        t.drive_wheel(7, (2.55, 1.48, 4.48), 0.62, 0.84, green, teeth=12, spokes=6, dark=dark)
        rollers = [(2.73 - i * 1.33, 1.86, 0.27) for i in range(5)]
        for i, (z, y, r) in enumerate(rollers):
            t.roller(8 + i, (2.55, y, z), r, 0.6, green)
        t.track(wheels + rollers, 1.95, 3.15, 35, TRACK, "chevrons", 0.08, 0.08, top_pads=False)
        t.fender(1.85, 3.28, [(-5.36, 1.82, 0.10), (-5.08, 2.22, 0.34), (-4.62, 2.56, 0.44), (-2.60, 2.58, 0.46),
                              (4.30, 2.58, 0.46), (4.95, 2.34, 0.42), (5.46, 1.86, 0.10)])
        for z in (-2.62, 2.86):
            t.block((3.29, 2.36, z), (0.04, 0.40, 0.05), shade(green, -0.15))
        t.rivets([(3.28, y, z) for z in (-2.75, -2.49, 2.73, 2.99) for y in (2.35,)], 0.045, (1, 0, 0))
        t.slab([(1.86, 2.52, 4.55), (1.86, 2.30, 4.94), (1.86, 1.86, 5.38), (1.86, 1.75, 4.55)], (0.05, 0, 0))
        for z in (-4.35, 4.42):
            t.block((2.58, 2.60, z), (1.35, 0.07, 0.08), shade(green, 0.08))
        with t.placed((2.62, 2.61, -3.62)):
            t.block((-0.05, 0, 0), (0.08, 0.06, 1.35), shade(green, 0.10), (0, 40, 0))
        # stowage boxes with hinged lids
        for z0, z1 in ((-2.66, -1.36), (-1.24, 1.80)):
            t.block((2.38, 2.80, (z0 + z1) / 2), (0.86, 0.48, z1 - z0), shade(green, -0.02))
            t.block((2.38, 3.07, (z0 + z1) / 2), (0.92, 0.09, z1 - z0 + 0.05), shade(green, 0.07), taper=(0.95, 0.99))
            for k in ((0.5,) if z0 < -2 else (0.16, 0.84)):
                z = z0 + (z1 - z0) * k
                t.block((2.76, 3.10, z), (0.22, 0.10, 0.18), dark)
        t.headlight(1.62, 2.84, -4.10, 0.17, 0.35)
        t.pipe([(1.40, 2.35, -4.38), (1.40, 3.08, -4.30), (1.84, 3.08, -4.30), (1.84, 2.50, -4.38)], 0.04, green, 3)
        t.shackle(0.70, 1.98, -4.84, -1)
        t.shackle(0.92, 1.40, 4.92, 1)
        # hatches of the driver and his mate on raised panels
        t.panel(0.40, 1.62, -3.22, -1.95, 3.15, 0.05, shade(green, 0.03), 0.14)
        t.hatch(1.05, -2.70, 3.20, 0.36, 0.05)
        t.block((1.05, 3.25, -3.12), (0.30, 0.12, 0.12), shade(green, 0.10))
        # engine deck
        t.slats(0.32, 1.72, 1.45, 3.00, 3.15, 8, "x", shade(green, -0.04))
        t.frame(0.32, 1.72, 1.45, 3.00, 3.15, 0.09, 0.08, shade(green, 0.05))
        with t.placed((0, 3.15, 3.2), (9.6, 0, 0)):
            t.slats(0.24, 1.30, 0.70, 1.30, 0.0, 4, "z", shade(green, -0.04))
            t.slats(0.24, 1.02, 1.42, 1.86, 0.0, 3, "z", shade(green, -0.04))
            t.block((1.30, 0.06, 0.25), (0.42, 0.07, 0.10), shade(green, 0.12))
        # spare links on the back plate
        with t.placed((0.92, 2.22, 5.10), (77, 0, 0)):
            t.spare_links(2, 0.56, 0.62, TRACK)
    t.shell([(0.86, [(1.50, -4.10), (1.86, -3.80), (1.86, 4.30), (1.55, 4.55)]),
             (1.62, [(1.52, -4.95), (1.90, -4.62), (1.90, 4.62), (1.62, 4.92)]),
             (1.95, [(1.48, -4.86), (1.90, -4.50), (1.90, 4.66), (1.60, 4.98)]),
             (2.66, [(1.36, -4.02), (1.92, -3.72), (1.92, 4.66), (1.45, 5.15)]),
             (3.15, [(1.10, -3.42), (1.84, -3.10), (1.84, 3.20), (1.24, 5.02, 2.86)])])
    # the hump under the gun
    t.loft([[(-0.62, 2.60, -4.12), (0.62, 2.60, -4.12), (0.75, 2.60, -2.2), (-0.75, 2.60, -2.2)],
            [(-0.30, 3.24, -3.42), (0.30, 3.24, -3.42), (0.48, 3.26, -2.2), (-0.48, 3.26, -2.2)]], shade(green, 0.04), "hull")
    t.ball_gun((1.12, 2.42, -4.26), 0.36, 0.42, 25)
    # the exhaust trunk on the back plate
    t.block((0, 2.30, 5.12), (0.72, 0.72, 0.16), shade(green, 0.04), (-13, 0, 0), taper=(0.9, 1))
    t.pipe([(-0.36, 2.58, 5.16), (-0.36, 2.02, 5.32), (0, 1.80, 5.34), (0.36, 2.02, 5.32), (0.36, 2.58, 5.16)], 0.05,
           shade(green, 0.12), 4)
    t.block((0, 1.42, 5.02), (0.44, 0.30, 0.30), dark, taper=(0.8, 0.8))
    # luggage on the mudguards
    for x in (-1, 1):
        t.roll(3.05 * x, 2.82, -1.10, 1.62, 0.21, TARP_BROWN, n=3)
    t.roll(2.45, 2.96, 2.05, 4.00, 0.40, TARP_BROWN, squash=(1.18, 0.92))
    t.block((-2.45, 2.88, 3.02), (0.90, 0.58, 1.90), SOOT_GREY, taper=(0.72, 0.94))
    for z in (2.45, 3.60):
        t.block((-2.45, 2.90, z), (0.94, 0.60, 0.08), shade(SOOT_GREY, -0.2), taper=(0.74, 1))
    t.pipe([(-2.40, 2.92, 3.90), (-2.40, 2.92, 4.22), (-2.48, 2.88, 4.48)], 0.13, shade(SOOT_GREY, -0.1), 6)
    t.pipe([(2.40, 2.86, 3.95), (2.40, 2.86, 4.45)], 0.11, GUNMETAL, 6)
    with t.placed((2.25, 2.62, -3.40), (0, 0, 0)):
        t.spare_links(2, 0.46, 0.70, TRACK)

    with t.on("turret"):
        t.lathe((0, 3.08, -0.25), (0, 1, 0), [(0, 1.78), (0.22, 1.78)], dark, 12)
        t.shell([(3.26, [(1.05, -1.90), (1.62, -1.40), (1.86, -0.20), (1.62, 0.90), (0.95, 1.55)]),
                 (3.55, [(1.18, -2.06), (1.82, -1.45), (2.05, -0.15), (1.80, 1.35), (0.98, 2.34, 3.78)]),
                 (4.48, [(1.10, -1.80), (1.73, -1.20), (1.94, -0.05), (1.66, 1.42), (0.98, 2.52)]),
                 (4.86, [(0.90, -1.22), (1.40, -0.90), (1.62, 0.05), (1.36, 1.32), (0.82, 2.26, 4.80)])], bottom=dark)
        t.cupola((0.86, 4.78, 0.12), [(0, 0.80), (0.14, 0.78), (0.34, 0.60), (0.46, 0.46), (0.54, 0.20)], 1, 8,
                 size=(0.34, 0.13))
        t.pipe([(0.60, 5.12, 0.74), (1.12, 5.12, 0.74)], 0.09, shade(green, 0.08), 6)
        t.hatch(-0.62, 0.35, 4.82, 0.44, 0.06, handle=False)
        for x in (-0.76, -0.48):
            t.block((x, 4.94, 0.45), (0.07, 0.06, 0.62), dark, (0, 30, 0))
        t.periscope(0.92, -0.98, 4.74, 0.30, 0.16)
        t.bump(-0.62, -0.66, 4.82, 0.20, 0.12)
        t.panel(-0.80, -0.44, -1.08, -0.92, 4.80, 0.08, shade(green, 0.10))
        t.bump(0.62, 1.90, 4.76, 0.24, 0.14)
        # the aerial
        t.bump(-0.80, 1.72, 4.70, 0.20, 0.16)
        t.pipe([(-0.80, 4.82, 1.72), (-0.80, 5.12, 1.72)], 0.06, green, 5)
        t.pipe([(-0.80, 5.10, 1.72), (-0.80, 6.45, 1.80)], [0.026, 0.012], GUNMETAL, 4)
        # the machine gun on its post
        t.lathe((0, 4.76, 0.98), (0, 1, 0), [(0, 0.17), (0.12, 0.13), (0.62, 0.10)], green, 7)
        t.block((0, 5.42, 0.98), (0.22, 0.14, 0.34), dark)
        t.block((0, 5.60, 1.18), (0.20, 0.26, 0.86), GUNMETAL)
        t.block((0, 5.60, 1.64), (0.14, 0.16, 0.10), RUST)
        t.lathe((0, 5.62, 0.76), (0, 0, -1), [(0, 0.10), (0.52, 0.085)], shade(GUNMETAL, 0.10), 6)
        t.pipe([(0, 5.62, 0.26), (0, 5.62, -0.98)], 0.045, GUNMETAL, 5)
        t.block((-0.34, 5.56, 1.00), (0.44, 0.34, 0.26), shade(CANVAS, -0.2))
        # rails and hooks on the right, spare links on the left
        for z in (-0.72, 0.02, 0.70):
            t.pipe([(1.62, 4.44, z), (2.12, 4.36, z * 0.80)], 0.05, green, 4)
        t.pipe([(2.05, 4.38, -0.64), (2.16, 4.38, 0.0), (2.05, 4.38, 0.62)], 0.05, shade(green, 0.08), 4)
        with t.placed((-1.99, 3.98, -0.35), (82, -95, 0)):
            for z in (-0.34, 0.0, 0.34):
                with t.placed((0, 0, z), (0, 90, 0)):
                    t.spare_links(1, 0.32, 0.98, TRACK)
        with t.placed((-1.86, 4.05, 0.98), (82, -108, 0)):
            t.panel(-0.26, 0.26, -0.28, 0.24, 0.0, 0.10, shade(green, 0.08), 0.07)
        with t.both():
            t.pipe([(0.98, 4.66, -1.42), (1.00, 4.92, -1.38), (1.05, 4.92, -1.18), (1.05, 4.74, -1.12)], 0.045,
                   shade(green, 0.12), 4)
            t.block((0.62, 4.20, 2.56), (0.10, 0.26, 0.16), shade(green, 0.10))
            t.block((1.44, 4.22, 1.86), (0.12, 0.24, 0.14), shade(green, 0.10), (0, 60, 0))
        t.block((0, 4.16, 2.62), (0.34, 0.42, 0.22), shade(green, 0.05), (4, 0, 0))
    with t.on("barrel"):
        ring = lambda x, r, k: [(x, 3.92 + r * math.cos(math.tau * (i + 0.5) / 8) * 0.97,
                                 -1.90 - r * k * math.sin(math.tau * (i + 0.5) / 8)) for i in range(8)]
        t.loft([ring(-1.24, 0.38, 0.8), ring(-1.02, 0.60, 1.0), ring(-0.35, 0.62, 1.12), ring(0.35, 0.62, 1.12),
                ring(1.02, 0.60, 1.0), ring(1.24, 0.38, 0.8)], shade(green, 0.04), "barrel")
        t.lathe((0, 3.90, -2.3), (0, 0, -1), [(0, 0.60), (0.36, 0.46), (0.42, 0.36), (0.84, 0.31)], shade(green, 0.06), 8)
        t.lathe((0, 3.90, -3.1), (0, 0, -1), [(0, 0.225), (0.7, 0.20), (4.4, 0.155)], GUNMETAL, 8)
        t.muzzle_brake(3.90, -8.48, 0.32, 0.95, 0.16, GUNMETAL, 6)
        t.lathe((0.76, 4.08, -2.38), (0, 0, -1), [(0, 0.13), (0.16, 0.12)], shade(green, -0.05), 6, cap=VOID)
        t.pipe([(-0.78, 4.02, -2.35), (-0.78, 4.02, -2.66)], 0.055, GUNMETAL, 6)
        t.block((0, 4.52, -1.92), (2.00, 0.08, 0.22), shade(green, 0.10))
    return t


def enemy_heavy_tank():
    """A square fortress on wide tracks: overlapping wheels, two chimneys, ropes and links hung on every wall."""
    t = Tank((0, 3.42, 0.20), (0, 4.10, -1.55), SLATE_DEEP, seed=7)
    grey = t.main
    dark = shade(grey, -0.42)
    with t.both():
        t.drive_wheel(0, (2.60, 1.31, -4.29), 0.66, 0.84, grey, teeth=12, spokes=6, dark=dark)
        wheels = [(-4.29, 1.31, 0.66)]
        for i in range(4):
            for k, x, look in ((0, 2.92, grey), (1, 2.52, shade(grey, -0.10))):
                z = -3.04 + i * 1.783 + k * 0.90
                wheels.append((z, 0.82, 0.64))
                t.road_wheel(1 + i * 2 + k, (x, 0.82, z), 0.64, 0.30, look, 7 if k else 9, dish=0.08, step=False,
                             hub=not k, spokes=0.05)
        t.drive_wheel(9, (2.60, 1.08, 4.32), 0.58, 0.80, grey, spokes=7, dark=dark, hub=0.36)
        wheels.append((4.32, 1.08, 0.58))
        over = [(z, 0.82, 0.68) for z in (3.19, 1.41, -0.37, -2.14)]
        t.track(wheels + over, 1.90, 3.24, 35, TRACK_BROWN, "bars", 0.08, 0.09, horns=0,
                covered=False)
        # mudguards: flat at the front, a flared strip along the side, flaps at the back
        t.fender(1.80, 3.24, [(-5.10, 2.10, 0.20), (-4.90, 2.24, 0.12), (-3.55, 2.50, 0.12)])
        t.block((2.55, 2.40, -4.42), (0.10, 0.07, 0.30), dark, (-11, 0, 0))
        t.rivets([(x, 2.34, -4.62) for x in (2.0, 3.1)], 0.05)
        for i in range(4):
            z0, z1 = -3.66 + i * 2.115, -3.66 + (i + 1) * 2.115 - 0.04
            low = [2.32 - (z + 3.66) * 0.047 for z in (z0, z1)]
            t.slab([(2.80, low[0] + 0.46, z0), (2.80, low[1] + 0.46, z1), (3.30, low[1], z1), (3.30, low[0], z0)],
                   (-0.03, -0.06, 0), shade(grey, 0.07 if i % 2 else 0.03))
            t.rivets([(2.85, (low[0] + low[1]) / 2 + 0.42, z0 + 0.35 + k * 1.3) for k in (0.5,) if i % 2], 0.05,
                     (0.7, 0.7, 0))
        t.slab([(1.95, 2.16, 4.76), (3.20, 2.16, 4.76), (3.20, 1.55, 5.42), (1.95, 1.55, 5.42)], (0, 0.06, 0.03),
               shade(grey, 0.06))
        t.block((2.55, 2.34, 4.95), (0.80, 0.26, 0.24), shade(grey, 0.02))
        t.shackle(1.72, 1.75, -5.10, -1, 0.14)
        t.shackle(1.72, 1.75, 4.90, 1, 0.14)
        t.block((1.80, 1.75, -4.95), (0.16, 1.05, 0.40), shade(grey, 0.04))
        # roof: hatches and grilles
        t.hatch(1.40, -2.62, 3.38, 0.46, 0.05)
        t.slats(1.00, 2.32, 2.14, 3.18, 3.38, 7, "x", shade(grey, 0.02))
        t.frame(1.00, 2.32, 2.14, 3.18, 3.38, 0.09, 0.08, shade(grey, 0.06))
        t.slats(1.00, 2.32, 4.02, 4.66, 3.41, 5, "z", shade(grey, 0.02))
        t.panel(0.92, 2.40, 3.94, 4.74, 3.37, 0.04, shade(grey, 0.06))
        t.block((1.52, 3.42, 3.62), (0.30, 0.10, 0.30), shade(grey, 0.08), taper=(0.8, 0.8))
        # towing ropes: an eye at the front, around the grille and back
        y = 3.44
        t.pipe([(2.28, y, -0.75), (2.16, y, 0.60), (2.10, y, 1.45), (1.60, 3.50, 2.30), (1.05, 3.50, 3.05),
                (1.10, y, 3.62), (1.62, y, 3.88), (2.30, y, 3.72), (2.52, y, 2.90), (2.56, y, 1.40), (2.54, y, -0.60)],
               0.055, ROPE, 3)
        for x in (2.28, 2.54):
            t.pipe([(x, y, -0.55), (x, y, -1.15)], 0.075, shade(grey, 0.15), 5)
            t.pipe([(x, y, -1.10), (x - 0.12, y, -1.42), (x, y, -1.66), (x + 0.12, y, -1.42), (x, y, -1.10)], 0.045,
                   shade(grey, 0.15), 3)
        for x in (2.36, 2.46):
            t.pipe([(x, y, -0.35), (x, y, 1.25)], 0.045, WOOD, 4)
        for z in (-0.12, 1.02):
            t.block((2.40, 3.44, z), (0.42, 0.14, 0.08), dark)
        # chimneys on the back plate
        t.lathe((0.75, 1.72, 5.24), (0, 1, 0), [(0, 0.26), (0.18, 0.37), (1.52, 0.37), (1.62, 0.30), (1.60, 0.20)], SOOT, 8,
                cap=VOID)
        t.block((0.75, 1.95, 5.05), (0.92, 0.72, 0.36), shade(grey, -0.05), taper=(0.92, 0.9))
        t.rivets([(0.75 + s * 0.42, y, 5.22) for s in (-1, 1) for y in (2.0,)], 0.05, (0, 0, 1))
    side = [(-4.50, 0.74), (-5.02, 1.15), (-5.06, 2.14), (-3.55, 2.46), (4.80, 2.46), (4.86, 1.15), (4.50, 0.74)]
    t.loft([[(x, y, z) for z, y in side] for x in (-1.84, 1.84)], grey, "hull")
    t.shell([(2.28, [(2.80, -3.72), (2.80, 4.88)]), (3.38, [(2.80, -3.54), (2.80, 4.80)])])
    # the front: links, the ball gun, the driver's visor and a spade
    t.block((0, 2.10, -5.10), (2.95, 0.10, 0.12), shade(grey, 0.05))
    t.block((0, 1.36, -5.08), (2.95, 0.10, 0.14), shade(grey, 0.05))
    with t.placed((0, 1.73, -5.04), (-90, 0, 0)):
        t.spare_links(8, 2.80, 0.66)
    t.ball_gun((1.10, 2.92, -3.66), 0.35, 0.42, 9)
    with t.placed((-0.95, 2.86, -3.70), (9, 0, 0)):
        t.block((0, 0, 0), (1.18, 0.56, 0.20), shade(grey, 0.05), taper=(0.84, 1))
        t.block((0, 0.10, -0.12), (0.76, 0.34, 0.12), shade(grey, 0.10), taper=(0.92, 0.7))
        t.block((0, 0.0, -0.18), (0.62, 0.09, 0.05), VOID)
    with t.placed((0.15, 2.36, -4.28), (-12, 0, 0)):
        with t.placed((0, 0, 0), (0, -90, 0)):
            t.tool("shovel", 2.1)
    # odds and ends on the roof
    t.block((0.72, 3.46, -2.58), (0.56, 0.18, 0.50), WOOD)
    t.block((0.72, 3.56, -2.58), (0.60, 0.04, 0.06), shade(WOOD, 0.2))
    with t.placed((-0.62, 3.38, -2.55), (0, 0, 0)):
        t.tool("hammer", 0.9)
    with t.placed((2.42, 3.38, -2.75), (0, 0, 0)):
        t.tool("axe", 0.9)
    t.lathe((0, 3.38, 3.42), (0, 1, 0), [(-0.02, 0.44), (0.08, 0.42), (0.15, 0.10)], shade(grey, 0.04), 9)
    t.bump(-0.28, 4.40, 3.38, 0.25, 0.14)
    t.panel(0.10, 0.62, 4.15, 4.60, 3.38, 0.05, shade(grey, 0.06))
    # long ropes and a jack on the walls, a crank on the back
    with t.both():
        x = 2.84
        t.pipe([(x, 3.10, 4.35), (x, 3.20, 2.0), (x, 3.18, -0.8), (x, 3.18, -2.95), (x, 3.06, -3.12), (x, 2.96, -2.90),
                (x, 3.00, -1.0), (x, 2.95, 1.6), (x, 2.90, 4.10), (x, 3.00, 4.42), (x, 3.10, 4.35)], 0.05, ROPE, 3)
        for z in (-2.3, 0.4, 3.2):
            t.block((2.83, 3.09, z), (0.12, 0.34, 0.08), shade(grey, 0.06))
    t.lathe((0, 2.66, 4.84), (0, 0, 1), [(0, 0.27), (0.08, 0.24)], shade(grey, 0.08), 4, phase=0, squash=(0.8, 1.2))
    t.lathe((0, 1.68, 4.84), (0, 0, 1), [(0, 0.21), (0.10, 0.18), (0.14, 0.08)], shade(grey, 0.05), 8)
    with t.placed((1.62, 2.62, 4.86), (90, 0, 0)):
        with t.placed((0, 0, 0), (0, 90, 0)):
            t.tool("axe", 0.95)

    with t.on("turret"):
        t.lathe((0, 3.34, 0.20), (0, 1, 0), [(0, 1.66), (0.26, 1.66)], dark, 12)
        plan = [(1.34, -1.70), (1.80, -0.15), (1.88, 0.55), (1.62, 1.32), (1.08, 1.86), (0.40, 2.08)]
        lift = [4.60, 4.87, 4.87, 4.87, 4.87, 4.87]
        t.shell([(3.54, plan), (4.8, [(x, z, h - 0.05) for (x, z), h in zip(plan, lift)]),
                 (4.87, [(x * 0.96, z * 0.97, h) for (x, z), h in zip(plan, lift)])], bottom=dark, fold=1)
        t.cupola((-0.78, 4.84, 0.84), [(0, 0.80), (0.06, 0.80), (0.08, 0.73), (0.40, 0.72), (0.46, 0.62), (0.54, 0.40)], 2, 5,
                 VOID, (0.36, 0.08), 10)
        for a in range(4):
            with t.placed((-0.78, 5.32, 0.84), (0, 45 + 90 * a, 0)):
                t.block((0, 0.0, -0.52), (0.26, 0.07, 0.13), shade(grey, 0.12))
        t.block((-0.78, 5.40, 1.02), (0.12, 0.07, 0.36), dark)
        t.panel(0.62, 1.40, -0.02, 0.80, 4.86, 0.06, shade(grey, 0.05), 0.16)
        t.pipe([(1.10, 4.90, 0.22), (1.10, 5.02, 0.24), (1.10, 5.02, 0.54), (1.10, 4.90, 0.56)], 0.03, dark, 4)
        for z in (0.14, 0.64):
            t.block((0.66, 4.93, z), (0.22, 0.08, 0.12), dark)
        t.bump(0.90, 1.32, 4.86, 0.25, 0.10)
        t.block((0.98, 4.90, -0.62), (0.28, 0.20, 0.28), shade(grey, 0.06))
        bin_plan = [(1.15, 1.70), (1.22, 2.45), (0.95, 2.82), (0.40, 3.00)]
        t.shell([(3.62, bin_plan), (4.70, bin_plan)], shade(grey, -0.07))
        lid = [(x * 1.03, z + 0.03) for x, z in bin_plan]
        t.shell([(4.68, lid), (4.79, lid)], shade(grey, 0.09))
        for x in (-0.80, 0.80):
            t.block((x, 4.80, 2.36), (0.16, 0.05, 0.30), dark, (0, -18 * x, 0))
            t.block((x * 0.72, 4.60, 2.93), (0.14, 0.24, 0.08), dark, (0, 18 * x, 0))
        with t.both():
            # spare links in four columns, round ports in front of them and behind
            for z, x, yaw in ((-0.02, 1.83, 86), (0.33, 1.87, 90), (0.70, 1.85, 100), (1.03, 1.74, 108)):
                with t.placed((x, 4.18, z), (90, yaw, 0)):
                    for k in (-0.30, 0.30):
                        with t.placed((0, 0, k)):
                            t.spare_links(1, 0.31, 0.56)
            with t.placed((1.55, 4.20, -0.98), (90, 73, 0)):
                t.lathe((0, 0, 0), (0, 1, 0), [(-0.05, 0.21), (0.06, 0.20), (0.10, 0.13)], shade(grey, 0.10), 8)
            with t.placed((1.38, 4.14, 1.58), (90, 135, 0)):
                t.lathe((0, 0, 0), (0, 1, 0), [(-0.05, 0.30), (0.07, 0.29)], shade(grey, 0.08), 8, squash=(0.8, 1.1))
                t.block((0, 0.08, 0), (0.08, 0.05, 0.28), VOID)
    with t.on("barrel"):
        plate = [(-1.42, 3.62), (-1.30, 3.54), (1.30, 3.54), (1.42, 3.62), (1.42, 4.46), (1.30, 4.56), (-1.30, 4.56),
                 (-1.42, 4.46)]
        t.loft([[(x * k, 4.05 + (y - 4.05) * k, z) for x, y in plate] for z, k in ((-1.62, 1.0), (-2.00, 1.0), (-2.12, 0.93))],
               shade(grey, 0.04), "barrel")
        t.lathe((0, 4.10, -2.06), (0, 0, -1), [(0, 0.50), (0.12, 0.47), (0.16, 0.38), (0.36, 0.34), (1.52, 0.31)],
                [shade(grey, 0.10), shade(grey, 0.05), grey, grey], 8)
        t.rivets([(0.42 * c, 4.10 + 0.42 * s, -2.18) for c in (-0.67, 0.67) for s in (-0.67, 0.67)], 0.06, (0, 0, -1),
                 shade(grey, 0.2))
        t.lathe((0, 4.10, -3.5), (0, 0, -1), [(0, 0.24), (1.35, 0.22), (1.40, 0.18), (3.80, 0.15)], SOOT, 8)
        t.muzzle_brake(4.10, -8.30, 0.28, 0.98, 0.16, SOOT)
        t.lathe((0.86, 4.14, -2.10), (0, 0, -1), [(0, 0.11), (0.06, 0.10)], dark, 6, cap=VOID)
        t.block((-0.80, 4.16, -2.13), (0.58, 0.26, 0.10), shade(grey, 0.09), taper=(0.9, 1))
        for x in (-0.72, -0.88):
            t.rivets([(x, 4.16, -2.185)], 0.05, (0, 0, -1), VOID)
    return t


def main():
    wanted = [a for a in os.environ.get("TANKS", "").split(",") if a]  # e.g. TANKS=heavy_tank while working on one
    for build, scale in ((medium_tank, 0.500), (enemy_medium_tank, 0.460), (heavy_tank, 0.552), (enemy_heavy_tank, 0.565)):
        if not wanted or build.__name__ in wanted:
            build().save(build.__name__, scale)


if __name__ == "__main__":
    main()
