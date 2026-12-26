"""Shared bricks for the voxel buildings: a voxel grid to draw in, walls, roofs, windows, and saving.

One voxel is 10 cm. You draw as seen from the front: x to the right, y up, z away from you, and the front
wall stands at z = 0. Saving turns this into game axes (the front faces -z). Run a script here to
write assets/buildings/<name>.tres again, then import the project. Coordinates may reach
`margin` voxels outside the size: steps, eaves, barrels and later the rubble need that room.
"""
import base64
import random
import struct
import zlib
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "assets" / "buildings"
PLASTER, BRICK, STONE, WOOD, TILE, GLASS, METAL, CLOTH, CONCRETE = range(9)
# patterns of assets/shaders/voxel.gdshader; boards and tiles run along an axis
PLAIN, P_PLASTER, P_BRICK, P_STONE, ALONG_X, ALONG_Y, ALONG_Z, TILE_X, TILE_Z, P_STRAW, P_FLOOR = range(11)

# name: colour, material, pattern. Append new entries at the end. A saved byte has room for 62 of them (0 is air,
# 63 is a pane), so a building that uses names after the first BASE gets them in the places of names it does not use.
PALETTE = {
    "plaster": ("e6d9b8", PLASTER, P_PLASTER),
    "plaster_light": ("efe5ca", PLASTER, P_PLASTER),
    "plaster_stain": ("d3bd8d", PLASTER, P_PLASTER),
    "plaster_dark": ("bda473", PLASTER, P_PLASTER),
    "plaster_room": ("dccfac", PLASTER, P_PLASTER),
    "brick": ("a84a36", BRICK, P_BRICK),
    "brick_dark": ("8f3f30", BRICK, P_BRICK),
    "stone": ("948b78", STONE, P_STONE),
    "stone_light": ("aca48f", STONE, P_STONE),
    "stone_trim": ("a59f8e", STONE, PLAIN),
    "earth": ("6b533a", STONE, PLAIN),
    "tile_x": ("a5483a", TILE, TILE_X),
    "tile_z": ("a5483a", TILE, TILE_Z),
    "tile_ridge": ("91402f", TILE, PLAIN),
    "wood_x": ("7e5d3a", WOOD, ALONG_X),
    "wood_y": ("7e5d3a", WOOD, ALONG_Y),
    "wood_z": ("7e5d3a", WOOD, ALONG_Z),
    "dark_x": ("5a422c", WOOD, ALONG_X),
    "dark_y": ("5a422c", WOOD, ALONG_Y),
    "dark_z": ("5a422c", WOOD, ALONG_Z),
    "barn_x": ("75604a", WOOD, ALONG_X),
    "barn_y": ("75604a", WOOD, ALONG_Y),
    "barn_z": ("75604a", WOOD, ALONG_Z),
    "floor_x": ("866341", WOOD, ALONG_X),
    "floor_z": ("866341", WOOD, ALONG_Z),
    "beam_x": ("8d6b45", WOOD, ALONG_X),
    "beam_y": ("8d6b45", WOOD, ALONG_Y),
    "beam_z": ("8d6b45", WOOD, ALONG_Z),
    "honey": ("9c7142", WOOD, PLAIN),
    "shutter": ("80552e", WOOD, ALONG_Y),
    "brace": ("60401f", WOOD, PLAIN),
    "log_end": ("c79b62", WOOD, PLAIN),
    "bark": ("5b4129", WOOD, PLAIN),
    "floor_tile": ("c9bd9d", STONE, P_FLOOR),
    "zinc": ("5d656b", METAL, PLAIN),
    "iron": ("34373a", METAL, PLAIN),
    "steel": ("8f979c", METAL, PLAIN),
    "ember": ("ee7a26", METAL, PLAIN),
    "soot": ("29241f", BRICK, PLAIN),
    "linen": ("ece7da", CLOTH, PLAIN),
    "blanket": ("8d9562", CLOTH, PLAIN),
    "rug": ("8c3b34", CLOTH, PLAIN),
    "rug_edge": ("cbb07a", CLOTH, PLAIN),
    "straw": ("b39358", CLOTH, P_STRAW),
    "rope": ("b08a4e", CLOTH, PLAIN),
    "china": ("dfe6ea", PLASTER, PLAIN),
    "blue": ("4c6c86", CLOTH, PLAIN),
    "green": ("5d7a3c", CLOTH, PLAIN),
    "red": ("b23b2c", CLOTH, PLAIN),
    "dark": ("1f1812", WOOD, PLAIN),
    "water": ("3c5a63", CLOTH, PLAIN),
    "olive_x": ("7f7a50", WOOD, ALONG_X),
    "olive_y": ("7f7a50", WOOD, ALONG_Y),
    "olive_z": ("7f7a50", WOOD, ALONG_Z),
    "paint_x": ("667847", WOOD, ALONG_X),
    "paint_z": ("667847", WOOD, ALONG_Z),
    "sheet_x": ("66717a", METAL, ALONG_X),
    "sheet_y": ("66717a", METAL, ALONG_Y),
    "rust_x": ("7d5644", METAL, ALONG_X),
    "rust_y": ("7d5644", METAL, ALONG_Y),
    "green_x": ("748453", METAL, ALONG_X),
    "moss_x": ("63664a", WOOD, ALONG_X),
    "moss_z": ("63664a", WOOD, ALONG_Z),
    "timber_x": ("664a32", WOOD, ALONG_X),
    "timber_y": ("664a32", WOOD, ALONG_Y),
    "timber_z": ("664a32", WOOD, ALONG_Z),
    "tin_light": ("727c5a", METAL, PLAIN),
    "tin_dark": ("5b6549", METAL, PLAIN),
    "cobble": ("85837c", STONE, P_STONE),
    "pine_x": ("b48f60", WOOD, ALONG_X),
    "gunstock": ("8b4826", WOOD, PLAIN),
    "burlap": ("b8a27a", CLOTH, PLAIN),
    "burlap_dark": ("97825a", CLOTH, PLAIN),
    "slate_x": ("4d5262", TILE, TILE_X),
    "slate_z": ("4d5262", TILE, TILE_Z),
    "slate_rust": ("6f4d47", TILE, TILE_X),
    "slate_ridge": ("3f4350", TILE, PLAIN),
    "shingle_x": ("6b5039", TILE, TILE_X),
    "shingle_ridge": ("59422e", TILE, PLAIN),
    "stone_warm": ("9b8867", STONE, P_STONE),
    "brass": ("b98a30", METAL, PLAIN),
    "concrete": ("93918a", CONCRETE, P_PLASTER),
    "concrete_dark": ("7f7d74", CONCRETE, P_PLASTER),
    "concrete_light": ("a9a79e", CONCRETE, P_PLASTER),
    "moss": ("6f7d3c", CLOTH, PLAIN),
    "grass_y": ("86a043", CLOTH, PLAIN),
    "red_wall": ("a8473a", PLASTER, P_PLASTER),
}
INDEX = {name: i + 1 for i, name in enumerate(PALETTE)}
BASE = 61
PANE = 255  # while drawing
SAVED_PANE = 63


class Build:
    """A grid of palette names. `size` is the footprint and height, `margin` the free room around it:
    one number, or one for x and one for z."""

    def __init__(self, name, size, margin=6, seed=1):
        self.name = name
        self.w, self.h, self.d = size
        self.mx, self.mz = margin if isinstance(margin, tuple) else (margin, margin)
        self.nx, self.ny, self.nz = self.w + 2 * self.mx, self.h + 1, self.d + 2 * self.mz
        self.cells = bytearray(self.nx * self.ny * self.nz)
        self.panes = []
        self.parts = []
        self.cut = 1000
        self.reach = 24  # see VoxelGrid.unsupported: how far floors and eaves may span
        self.origin = (self.w / 2, 0, self.d / 2)
        self.pivot = (0, 0, 0)
        self.axis = (0, 1, 0)
        self.rng = random.Random(seed)

    def _index(self, x, y, z):
        return (y * self.nz + z + self.mz) * self.nx + x + self.mx

    def set(self, x, y, z, name):
        if not (-self.mx < x < self.w + self.mx - 1 and 0 <= y < self.h and -self.mz < z < self.d + self.mz - 1):
            raise ValueError(f"{self.name}: ({x}, {y}, {z}) is outside the grid")
        self.cells[self._index(x, y, z)] = INDEX[name] if name else 0

    def get(self, x, y, z):
        return self.cells[self._index(x, y, z)]

    def box(self, x0, y0, z0, x1, y1, z1, name):
        """Fills a box, both corners included. `name` may be a function (x, y, z) -> name; None clears."""
        for y in range(y0, y1 + 1):
            for z in range(z0, z1 + 1):
                for x in range(x0, x1 + 1):
                    self.set(x, y, z, name(x, y, z) if callable(name) else name)

    def clear(self, x0, y0, z0, x1, y1, z1):
        self.box(x0, y0, z0, x1, y1, z1, None)

    def pane(self, x0, y0, z0, x1, y1, z1, kind=0):
        """A window (kind 0) or a wire net (kind 1), one voxel thick, drawn as one flat sheet."""
        for y in range(y0, y1 + 1):
            for z in range(z0, z1 + 1):
                for x in range(x0, x1 + 1):
                    self.cells[self._index(x, y, z)] = PANE
        self.panes.append((x0, y0, z0, x1, y1, z1, kind))

    def part(self, other, pivot, axis=(0, 1, 0)):
        """A moving part drawn in its own Build; its `origin` ends up at `pivot` (cell corners)."""
        other.pivot, other.axis = pivot, axis
        self.parts.append(other)

    # --- larger pieces ---

    def side(self, which):
        return Side(self, which)

    def gable_roof(self, x0, z0, x1, z1, eaves, ridge="x", tile=True, rafter_step=9, over=0, wood="beam"):
        """Tiles two voxels thick at 45 degrees over the box, on rafters and laths. Returns the height function."""
        lo, hi = (z0, z1) if ridge == "x" else (x0, x1)

        def height(c):
            return eaves + min(c - lo, hi - c)

        a0, a1 = (x0, x1) if ridge == "x" else (z0, z1)
        for c in range(lo, hi + 1):
            y = height(c)
            for a in range(a0, a1 + 1):
                x, z = (a, c) if ridge == "x" else (c, a)
                top = "tile_" + ridge if tile else wood + "_" + ridge
                if y >= height((lo + hi) // 2) - (0 if (hi - lo) % 2 else 0):
                    top = "tile_ridge" if tile else top
                self.set(x, y, z, top)
                self.set(x, y + 1, z, top)
                inside = a0 + over <= a <= a1 - over and lo + over < c < hi - over
                if inside and rafter_step:
                    # rafters go up the slope, laths run across them
                    along = "z" if ridge == "x" else "x"
                    if (a - a0 - over) % rafter_step == rafter_step // 2:
                        if not self.get(x, y - 1, z):
                            self.set(x, y - 1, z, f"{wood}_{along}")
                    elif min(c - lo, hi - c) % 6 == 5 and not self.get(x, y - 1, z):
                        self.set(x, y - 1, z, f"{wood}_{ridge}")
        return height

    def gable_wall(self, height, lo, hi, a, thickness, base, name):
        """Fills the triangle under a roof: coordinate `a` for walls standing across x (ridge along x)."""
        for c in range(lo, hi + 1):
            for y in range(base, height(c)):
                for t in range(thickness):
                    self.set(a + t, y, c, name(c, y, t) if callable(name) else name)

    def barrel(self, x, z, y=0, r=3.2, tall=8, water=True):
        for yy in range(y, y + tall):
            bulge = r if y + 1 < yy < y + tall - 2 else r - 0.45
            for dz in range(-4, 5):
                for dx in range(-4, 5):
                    far = (dx * dx + dz * dz) ** 0.5
                    if far > bulge:
                        continue
                    hoop = yy in (y + 1, y + tall - 2)
                    if yy == y + tall - 1 and far < r - 1.4:
                        if water:
                            continue
                    if water and yy == y + tall - 2 and far < r - 1.4:
                        self.set(x + dx, yy, z + dz, "water")
                    else:
                        self.set(x + dx, yy, z + dz, "zinc" if hoop else "dark_y")

    def bale(self, x, y, z, long=9, wide=6, tall=5, turn=False):
        """A bale of straw with two cords."""
        dx, dz = (wide, long) if turn else (long, wide)
        for yy in range(tall):
            for zz in range(dz):
                for xx in range(dx):
                    along = zz if turn else xx
                    self.set(x + xx, y + yy, z + zz, "dark_x" if along in (2, long - 3) and self.edge(xx, yy, zz, dx, tall, dz) else "straw")
        for _ in range(int(long * 1.2)):  # stray stalks
            xx, zz = self.rng.randrange(dx), self.rng.randrange(dz)
            if self.rng.random() < 0.5 and not self.get(x + xx, y + tall, z + zz):
                self.set(x + xx, y + tall, z + zz, "straw")

    @staticmethod
    def edge(x, y, z, w, h, d):
        return x in (0, w - 1) or z in (0, d - 1) or y == h - 1

    # --- saving ---

    def _slots(self):
        """The names that go with the saved bytes 1, 2, 3...; the parts of a building share its palette."""
        names = list(PALETTE)
        used = {names[i - 1] for one in (self, *self.parts) for i in set(one.cells) if i not in (0, PANE)}
        slots = names[:BASE]
        free = [i for i, name in enumerate(slots) if name not in used]
        for name in names[BASE:]:
            if name in used:
                if len(slots) < 62:
                    slots.append(name)
                else:
                    slots[free.pop()] = name
        return slots

    def _pack(self, slots):
        nx, ny, nz = self.nx, self.ny, self.nz
        cells = bytearray(len(self.cells))
        for start in range(0, len(self.cells), nx):  # the game sees the front from -z, so left and right swap
            cells[start:start + nx] = self.cells[start:start + nx][::-1]
        table = bytearray(256)
        table[PANE] = SAVED_PANE
        for i, name in enumerate(slots):
            table[INDEX[name]] = i + 1
        cells = cells.translate(bytes(table))
        words_z, words_x = (nz + 59) // 60, (nx + 59) // 60
        bits_z, bits_x = [0] * (nx * ny * words_z), [0] * (nz * ny * words_x)
        for i, value in enumerate(cells):
            if value and value != SAVED_PANE:
                rest, x = divmod(i, nx)
                y, z = divmod(rest, nz)
                bits_z[(y * nx + x) * words_z + z // 60] |= 1 << (z % 60)
                bits_x[(y * nz + z) * words_x + x // 60] |= 1 << (x % 60)
        raw = bytes(cells) + struct.pack(f"<{len(bits_z)}q", *bits_z) + struct.pack(f"<{len(bits_x)}q", *bits_x)
        return zlib.compress(raw, 9)

    def _fields(self, slots, middle=(0, 0, 0)):
        def vector(kind, values):
            return f"{kind}({', '.join(f'{v:g}' for v in values)})"

        colors = ["0, 0, 0, 1"]
        entries = [PALETTE[name] for name in slots]
        for color, _, _ in entries:
            colors.append(", ".join(f"{int(color[i:i + 2], 16) / 255:.4f}" for i in (0, 2, 4)) + ", 1")
        panes = []
        for x0, y0, z0, x1, y1, z1, kind in self.panes:
            mx, mz, last = self.mx, self.mz, self.nx - 1
            panes += [last - x1 - mx, y0, z0 + mz, last - x0 - mx, y1, z1 + mz, kind, (x1 - x0 + 1) * (y1 - y0 + 1) * (z1 - z0 + 1)]
        ox, oy, oz = self.origin
        pivot = [round((p - c) * 0.1, 4) for p, c in zip(self.pivot, middle)]
        materials = bytes([0] + [m for _, m, _ in entries])
        patterns = bytes([0] + [p for _, _, p in entries])
        lines = [
            f"size = {vector('Vector3i', (self.nx, self.ny, self.nz))}",
            f"origin = {vector('Vector3', (self.nx - self.mx - ox, oy, oz + self.mz))}",
            f"cut_y = {self.cut}",
            f"reach = {self.reach}",
            f"colors = PackedColorArray({', '.join(colors)})",
            f'materials = PackedByteArray("{base64.b64encode(materials).decode()}")',
            f'patterns = PackedByteArray("{base64.b64encode(patterns).decode()}")',
            f'data = PackedByteArray("{base64.b64encode(self._pack(slots)).decode()}")',
            f"panes = PackedInt32Array({', '.join(map(str, panes))})",
            f'part_name = "{self.name}"',
            f"pivot = {vector('Vector3', (-pivot[0], pivot[1], pivot[2]))}",
            f"axis = {vector('Vector3', (-self.axis[0], self.axis[1], self.axis[2]))}",
        ]
        return ["script = ExtResource(\"1\")"] + lines

    def save(self):
        OUT.mkdir(parents=True, exist_ok=True)
        slots = self._slots()
        text = ['[gd_resource type="Resource" script_class="VoxelModel" format=3]', "",
                '[ext_resource type="Script" path="res://scripts/world/voxel_model.gd" id="1"]', ""]
        for i, part in enumerate(self.parts):
            text += [f'[sub_resource type="Resource" id="part_{i}"]', *part._fields(slots, self.origin), ""]
        text += ["[resource]", *self._fields(slots)]
        if self.parts:
            refs = ", ".join(f'SubResource("part_{i}")' for i in range(len(self.parts)))
            text.append(f'parts = Array[ExtResource("1")]([{refs}])')
        path = OUT / f"{self.name}.tres"
        path.write_text("\n".join(text) + "\n", encoding="utf-8", newline="\n")
        used = len(self.cells) - self.cells.count(0)
        print(f"{path.name}: {self.nx} x {self.ny} x {self.nz}, {used} voxels, {path.stat().st_size // 1024} KB")


class Side:
    """One outer wall drawn like a picture: u to the right as seen from outside, v up, d into the wall
    (negative = sticking out)."""

    def __init__(self, build, which):
        self.b, self.which = build, which
        self.length = build.w if which in ("front", "back") else build.d
        self.along = "x" if which in ("front", "back") else "z"

    def spot(self, u, v, d):
        b = self.b
        return {"front": (u, v, d), "back": (b.w - 1 - u, v, b.d - 1 - d),
                "right": (b.w - 1 - d, v, u), "left": (d, v, b.d - 1 - u)}[self.which]

    def set(self, u, v, d, name):
        if name and name.endswith("_u"):
            name = name[:-1] + self.along
        elif name and name.endswith("_d"):
            name = name[:-1] + ("z" if self.along == "x" else "x")
        self.b.set(*self.spot(u, v, d), name)

    def get(self, u, v, d):
        return self.b.get(*self.spot(u, v, d))

    def box(self, u0, v0, d0, u1, v1, d1, name):
        for v in range(v0, v1 + 1):
            for u in range(u0, u1 + 1):
                for d in range(d0, d1 + 1):
                    self.set(u, v, d, name)

    def pane(self, u0, v0, u1, v1, d, kind=0):
        a, b = self.spot(u0, v0, d), self.spot(u1, v1, d)
        self.b.pane(*map(min, a, b), *map(max, a, b), kind)

    def patch(self, u, v, wide, tall, name="brick", only="plaster", point=0):
        """Plaster that fell off: a ragged triangle (point 1 = up, -1 = down) or a blot (0)."""
        rng = self.b.rng
        wanted = {INDEX[n] for n in PALETTE if n.startswith(only)}
        for dv in range(tall):
            k = dv / max(1, tall)
            half = wide * 0.5 * (1 - k if point > 0 else k + 1 / tall if point < 0 else (1 - (2 * k - 1) ** 2) ** 0.5)
            left, right = round(-half + rng.uniform(-0.8, 0.8)), round(half + rng.uniform(-0.8, 0.8))
            for du in range(left, right):
                if 0 <= u + du < self.length and self.get(u + du, v + dv, 0) in wanted:
                    self.set(u + du, v + dv, 0, name)

    def stains(self, count, v0, v1):
        """Damp and cracks: short slanted runs and blots of darker plaster."""
        rng = self.b.rng
        good = {INDEX["plaster"], INDEX["plaster_light"]}
        for _ in range(count):
            u, v = rng.randrange(self.length), rng.randrange(v0, v1)
            slope = rng.choice((-1, 1))
            name = rng.choice(("plaster_stain", "plaster_stain", "plaster_dark", "plaster_light", "plaster_light"))
            if name == "plaster_dark":
                for i in range(rng.randrange(2, 5)):
                    uu, vv = u + i * slope, v + i
                    if 0 <= uu < self.length and vv < self.b.h and self.get(uu, vv, 0) in good:
                        self.set(uu, vv, 0, name)
                continue
            for dv in range(rng.randrange(1, 4)):
                for du in range(rng.randrange(2, 7)):
                    uu, vv = u + du + dv * slope, v + dv
                    if 0 <= uu < self.length and vv < self.b.h and self.get(uu, vv, 0) in good:
                        self.set(uu, vv, 0, name)

    def window(self, u, v, wide, tall, thickness, shutters=0, trim="stone_trim", sill=True):
        """An opening with a pane in it, a lintel and a sill; shutters are `shutters` voxels wide."""
        self.box(u, v, 0, u + wide - 1, v + tall - 1, thickness - 1, None)
        self.pane(u, v, u + wide - 1, v + tall - 1, min(1, thickness - 1))
        self.box(u - 1, v + tall, 0, u + wide, v + tall, 0, trim)
        if sill:
            self.box(u - 1, v - 1, -1, u + wide, v - 1, 0, trim)
        for left in (True, False) if shutters else ():
            start = u - shutters if left else u + wide
            for dv in range(tall):
                for du in range(shutters):
                    batten = dv in (1, tall - 2)
                    slant = (du if left else shutters - 1 - du) * (tall - 4) / max(1, shutters - 1)
                    brace = 1 < dv < tall - 2 and abs(dv - 2 - slant) < 0.95
                    self.set(start + du, v + dv, -1, "brace" if batten or brace else "shutter")

    def opening(self, u, v, wide, tall, thickness, frame="stone_trim", lintel=2, out=-1):
        """A doorway: cleared all the way through, with a frame."""
        self.box(u, v, 0, u + wide - 1, v + tall - 1, thickness - 1, None)
        if frame:
            self.box(u - 2 + (1 if lintel == 1 else 0), v, out, u - 1, v + tall - 1, 0, frame)
            self.box(u + wide, v, out, u + wide + (0 if lintel == 1 else 1), v + tall - 1, 0, frame)
            self.box(u - 2, v + tall, out, u + wide + 1, v + tall + lintel - 1, 0, frame)


def door(name, wide, tall, style="panel", wood="wood", heart=False):
    """A door leaf one voxel thick; its hinge is the left lower edge."""
    leaf = Build(name, (wide, tall, 1), margin=2)
    leaf.box(0, 0, 0, wide - 1, tall - 1, 0, wood + "_y")
    if style == "panel":
        for y0, y1 in ((2, tall // 2 - 1), (tall // 2 + 1, tall - 3)):
            for x0, x1 in ((1, wide // 2 - 1), (wide - wide // 2, wide - 2)):
                for y in range(y0, y1 + 1):
                    for x in range(x0, x1 + 1):
                        if y in (y0, y1) or x in (x0, x1):
                            leaf.set(x, y, 0, "brace")
    elif style == "glazed":
        leaf.pane(2, tall // 2 + 2, 0, wide - 3, tall - 3, 0)
        for x in range(2, wide - 2):
            for y in (2, tall // 2 - 2):
                leaf.set(x, y, 0, "brace")
        for y in range(2, tall // 2 - 1):
            leaf.set(2, y, 0, "brace")
            leaf.set(wide - 3, y, 0, "brace")
    else:  # boards with battens
        for y in (2, tall - 4):
            leaf.box(0, y, -1, wide - 1, y + 1, -1, "wood_x")
            leaf.box(0, y, -1, 1, y + 1, -1, "zinc")
    if heart:
        rows = ("01010", "11111", "11111", "01110", "00100")
        for r, row in enumerate(rows):
            for c, on in enumerate(row):
                if on == "1":
                    leaf.set((wide - 5) // 2 + c, tall - 7 - r, 0, None)
    leaf.set(wide - 2, tall // 2 - 1, -1, "steel")
    leaf.set(wide - 2, tall // 2, -1, "steel")
    leaf.origin = (0, 0, 0.5)
    return leaf
