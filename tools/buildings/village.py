"""The half-ruined village: a church and houses (docs/references/town_buildings.jpg, landmarks.jpg, map_overview.jpg)."""
from base import crate
from voxels import INDEX, PALETTE, PANE, Build, Side, door

NAMES = {i: name for name, i in INDEX.items()}
WALL = 3
FLOOR = 4  # the floor you walk on, one step above the ground
ROOFS = {
    "tile": ({"x": "tile_x", "z": "tile_z"}, None, "tile_ridge"),
    "slate": ({"x": "slate_x", "z": "slate_z"}, "slate_rust", "slate_ridge"),
    "shingle": ({"x": "shingle_x", "z": "shingle_x"}, "barn_x", "shingle_ridge"),
}


def noise(*numbers):
    """The same number from 0 to 1 for the same place, on every machine."""
    value = 2166136261
    for n in numbers:
        value = ((value ^ (n & 0xffff)) * 16777619) & 0xffffffff
        value ^= value >> 13
    return (value * 2654435761 & 0xffffffff) / 0x100000000


# --- walls ---

def brick_skin(x, y, z):
    along = (x + z + y % 2) // 2
    spot = noise(along // 3, y // 3, 5)
    pick = noise(along, y, 9)
    return "stone_light" if pick < 0.03 else "brick_dark" if spot < 0.25 and pick < 0.6 else "brick"


def plaster_skin(x, y, z):
    return "plaster"


def dirty_skin(x, y, z):
    spot = noise(x // 5, y // 4, z // 5) * 0.7 + noise(x // 2, y // 2, z // 2) * 0.3
    return "plaster_dark" if spot < 0.22 else "plaster_stain" if spot < 0.62 else "plaster"


def white_skin(x, y, z):
    return "plaster_stain" if noise(x // 4, y // 2, z // 4) < 0.05 else "plaster_light"


def stone_skin(x, y, z):
    pick = noise((x + z + y // 2 % 2 * 2) // 4, y // 2, 3)
    return "stone_warm" if pick < 0.17 else "stone_light" if pick < 0.5 else "stone"


def shell(b, top, skin, floor="floor_z", base=FLOOR - 1):
    """A base of stones, hollow walls three voxels thick up to `top`, and the lowest floor."""
    w, d = b.w, b.d
    b.box(-1, 0, -1, w, base, d, "stone")
    b.box(2, 0, 2, w - 3, FLOOR - 2, d - 3, "earth")
    b.clear(WALL, FLOOR - 1, WALL, w - WALL - 1, max(base, FLOOR), d - WALL - 1)
    b.box(WALL, FLOOR - 1, WALL, w - WALL - 1, FLOOR - 1, d - WALL - 1, floor)

    def wall(x, y, z):
        edge = min(x, w - 1 - x, z, d - 1 - z)
        return skin(x, y, z) if edge == 0 else "brick" if edge == 1 else "plaster_room"

    for x0, z0, x1, z1 in ((0, 0, w - 1, 2), (0, d - 3, w - 1, d - 1), (0, 3, 2, d - 4), (w - 3, 3, w - 1, d - 4)):
        b.box(x0, FLOOR, z0, x1, top, z1, wall)
        if base >= FLOOR:  # a high base shows outside only
            b.box(x0, FLOOR, z0, x1, base, z1, lambda x, y, z: "stone" if min(x, w - 1 - x, z, d - 1 - z) < 1 else wall(x, y, z))


def quoins(b, low, top, tall=4):
    """Corner stones that reach a voxel out of the walls, long and short in turns."""
    w, d = b.w, b.d
    for y in range(low, top + 1):
        odd = (y - low) // tall % 2
        name = "stone_light" if (y - low) % tall == tall - 1 else "stone_trim"  # joints between the blocks
        for x, z, ex, ez in ((-1, -1, 1, 1), (w, -1, -1, 1), (-1, d, 1, -1), (w, d, -1, -1)):
            for i in range(6 if odd else 3):
                b.set(x + i * ex, y, z, name)
            for i in range(3 if odd else 6):
                b.set(x, y, z + i * ez, name)


def belt(b, y0, y1, name, out=1):
    """A band around the house."""
    for x0, z0, x1, z1 in ((-out, -out, b.w - 1 + out, -1), (-out, b.d, b.w - 1 + out, b.d - 1 + out),
                           (-out, 0, -1, b.d - 1), (b.w, 0, b.w - 1 + out, b.d - 1)):
        along = "x" if x1 - x0 > z1 - z0 else "z"
        b.box(x0, y0, z0, x1, y1, z1, name + along if name.endswith("_") else name)


def brick_lintel(side, u, v, wide):
    """Bricks standing on end over a window."""
    for i in range(-1, wide + 1):
        side.box(u + i, v, -1, u + i, v + 2, 0, "brick_dark" if i % 2 else "brick")


def steps(b, x0, x1, z=-1, name="stone_light"):
    b.box(x0 + 1, FLOOR - 1, 0, x1 - 1, FLOOR - 1, 2, "stone_trim")
    b.box(x0 - 1, 0, z - 4, x1 + 1, 0, z - 3, name)
    b.box(x0, 0, z - 2, x1, 2, z - 1, name)
    b.box(x0, 0, z - 4, x1, 1, z - 3, name)
    b.box(x0, FLOOR - 1, z, x1, FLOOR - 1, z, name)


# --- roofs ---

def roof(b, x0, z0, x1, z1, eaves, kind, ridge="x", holes=(), over=4, wood="timber", keep=None, rafters=8, limit=None):
    """A gable roof at 45 degrees, two voxels thick, on rafters. `holes` = (along, across, half size along, half size across):
    there only rafters and laths are left. `keep(x, z)` may leave out more. Returns the height function (across the ridge)."""
    lo, hi, a0, a1 = (z0, z1, x0, x1) if ridge == "x" else (x0, x1, z0, z1)
    tiles, spots, cap = ROOFS[kind]
    across = "z" if ridge == "x" else "x"

    def height(c):
        return eaves + min(c - lo, hi - c)

    def put(a, y, c, name):
        x, z = (a, c) if ridge == "x" else (c, a)
        if limit is None or limit(x, y, z):
            b.set(x, y, z, name)

    for c in range(lo, hi + 1):
        y = height(c)
        for a in range(a0, a1 + 1):
            x, z = (a, c) if ridge == "x" else (c, a)
            open_here = keep is not None and not keep(x, z)
            for ha, hc, ra, rc in holes:
                far = ((a - ha) / ra) ** 2 + ((c - hc) / rc) ** 2
                open_here = open_here or far < 0.75 + 0.6 * noise(a // 2, c, 1)
            under = a0 + over <= a <= a1 - over and lo + 2 < c < hi - 2
            if under and rafters and (a - a0 - over) % rafters in (rafters // 2, rafters // 2 + 1):
                for yy in (y - 1, y - 2):
                    x, z = (a, c) if ridge == "x" else (c, a)
                    if b.get(x, yy, z) == 0:
                        put(a, yy, c, f"{wood}_{across}")
            if open_here:
                if under and min(c - lo, hi - c) % 5 == 0 and noise(a // 9, c, 4) < 0.8:
                    put(a, y, c, f"{wood}_{ridge}")
                continue
            name = tiles[ridge]
            if spots and noise((a + y % 2) // 2, c, 2) < 0.07:
                name = spots
            if y >= height((lo + hi) // 2) - 1:
                name = cap
            put(a, y, c, name)
            put(a, y + 1, c, name)
    return height


def under_roof(b, height, base, skin, ridge="x", t0=0, limit=None):
    """Walls up to the roof: the gables, and the strip on top of the long walls."""
    w, d = b.w, b.d
    span, length = (d, w) if ridge == "x" else (w, d)
    for c in range(span):
        for a in range(length):
            edge = min(a, length - 1 - a)
            if edge >= WALL and min(c, span - 1 - c) >= WALL:
                continue
            x, z = (a, c) if ridge == "x" else (c, a)
            layer = min(edge, c, span - 1 - c)
            for y in range(base, height(c)):
                if limit is None or limit(x, y, z):
                    b.set(x, y, z, skin(x, y, z) if layer == 0 else "brick" if layer == 1 else "plaster_room")


def gutters(b, x0, z0, x1, z1, eaves, ridge="x", pipe=2):
    """Gutters under both eaves, each with a pipe down to the ground near one corner."""
    lo, hi, a0, a1 = (z0, z1, x0, x1) if ridge == "x" else (x0, x1, z0, z1)
    wall = b.d if ridge == "x" else b.w
    at = (b.w if ridge == "x" else b.d) - 1 - pipe

    def put(a, y, c):
        b.set(*((a, y, c) if ridge == "x" else (c, y, a)), "zinc")

    for c, step, foot in ((lo - 1, 1, -2), (hi + 1, -1, wall + 1)):
        for a in range(a0, a1 + 1):
            put(a, eaves, c)
        y = eaves - 1
        put(at, y, c)
        while c != foot:
            c += step
            put(at, y, c)
            y -= 1
            put(at, y, c)
        for yy in range(0, y):
            put(at, yy, foot)


def chimney(b, x0, z0, x1, z1, top, name="brick"):
    """From the ground floor through the roof, open at the top."""
    b.box(x0, FLOOR, z0, x1, top, z1, name)
    b.box(x0 - 1, top - 3, z0 - 1, x1 + 1, top - 1, z1 + 1, name)
    b.box(x0 - 1, top - 2, z0 - 1, x1 + 1, top - 2, z1 + 1, "brick_dark" if name == "brick" else "stone_trim")
    b.clear(x0 + 2, top - 6, z0 + 2, x1 - 2, top, z1 - 2)
    b.box(x0 + 2, top - 7, z0 + 2, x1 - 2, top - 7, z1 - 2, "soot")


def flashing(b, height, x0, z0, x1, z1):
    """Lead around a chimney on the slope of a roof with its ridge along x."""
    for z in range(z0 - 1, z1 + 2):
        for x in ((x0 - 1, x1 + 1) if z0 <= z <= z1 else range(x0 - 1, x1 + 2)):
            b.set(x, height(z) + 2, z, "stone_trim")


# --- rooms ---

def storey(b, y, wood="floor_x"):
    b.box(WALL, y, WALL, b.w - WALL - 1, y, b.d - WALL - 1, wood)


def partition(b, x, low, top, doors, end=None):
    """A wall across the house (along z) with doorways at the given z."""
    b.box(x, low, WALL, x + 1, top, end or b.d - WALL - 1, "plaster_room")
    for z in doors:
        b.clear(x, low, z, x + 1, low + 19, z + 9)
        for zz in (z - 1, z + 10):
            b.box(x, low, zz, x + 1, low + 20, zz, "wood_y")
        b.box(x, low + 20, z - 1, x + 1, low + 20, z + 10, "wood_z")


def stairs(b, x0, z, low, top, wide=8):
    """Up to the left along the back wall; ends at x0. Clears the hole in the upper floor and rails it off."""
    count = (top - low + 1) // 2
    end = x0 + count * 2
    b.clear(x0 + 1, top, z, min(end + 2, b.w - WALL - 1), top, z + wide - 1)
    for i in range(count):
        x, y = end - i * 2, low + i * 2 + 1
        b.box(x - 1, y, z, x, y, z + wide - 1, "honey")
        b.box(x, y - 1, z, x, y - 1, z + wide - 1, "wood_z")
        for zz in (z, z + wide - 1):
            b.box(x - 1, max(low, y - 3), zz, x, y - 1, zz, "dark_x")
    for x in range(x0 + 1, min(end + 2, b.w - WALL - 1) + 1, 4):
        b.box(x, top + 1, z - 1, x, top + 7, z - 1, "beam_y")
    b.box(x0 + 1, top + 7, z - 1, min(end + 2, b.w - WALL - 1), top + 7, z - 1, "beam_x")


def table(b, x0, y, z0, x1, z1):
    b.box(x0, y + 7, z0, x1, y + 7, z1, "honey")
    for x in (x0, x1):
        for z in (z0, z1):
            b.box(x, y, z, x, y + 6, z, "wood_y")


def chair(b, x, y, z, back):
    b.box(x, y + 4, z, x + 3, y + 4, z + 3, "wood_x")
    for dx in (0, 3):
        for dz in (0, 3):
            b.box(x + dx, y, z + dz, x + dx, y + 3, z + dz, "dark_y")
    at = {"left": (0, 0, 0, 3), "right": (3, 0, 3, 3), "near": (0, 0, 3, 0), "far": (0, 3, 3, 3)}[back]
    b.box(x + at[0], y + 5, z + at[1], x + at[2], y + 9, z + at[3], "wood_y")


def bed(b, x, y, z, cover="blanket"):
    """Its head at the back, 10 x 19."""
    b.box(x, y, z, x + 9, y + 2, z + 18, "wood_z")
    b.box(x, y + 3, z, x + 9, y + 3, z + 18, "linen")
    b.box(x, y + 4, z, x + 9, y + 4, z + 12, cover)
    b.box(x + 1, y + 4, z + 14, x + 8, y + 4, z + 17, "linen")
    b.box(x, y, z + 19, x + 9, y + 9, z + 19, "honey")
    b.box(x, y, z - 1, x + 9, y + 5, z - 1, "honey")


def wardrobe(b, x, y, z):
    """8 x 5."""
    b.box(x, y, z, x + 7, y + 17, z + 4, "wood_y")
    b.box(x, y + 18, z - 1, x + 7, y + 18, z + 4, "honey")
    b.box(x + 4, y + 1, z, x + 4, y + 16, z, "dark_y")


def stove(b, x, y, z):
    """A range against the left wall, 7 x 10."""
    b.box(x, y, z, x + 6, y + 6, z + 9, "brick")
    b.box(x, y + 7, z, x + 6, y + 7, z + 9, "iron")
    b.box(x + 6, y + 2, z + 2, x + 6, y + 4, z + 4, "ember")
    b.box(x + 2, y + 8, z + 5, x + 4, y + 9, z + 7, "zinc")


def flower_box(side, u, v, wide):
    side.box(u, v, -3, u + wide - 1, v + 1, -1, "wood_u")
    for i in range(wide):
        side.box(u + i, v + 2, -3 + i % 2, u + i, v + 2 + i % 3 // 2, -2, ("green", "red", "green", "linen")[i % 4])


def two_rooms(b, ceiling, attic, split, back, cover="blanket", rug="rug"):
    """Kitchen left, hall with the stairs right, two bedrooms above."""
    w, d = b.w, b.d
    storey(b, ceiling)
    storey(b, attic)
    partition(b, split, FLOOR, ceiling - 1, (22,))
    partition(b, split, ceiling + 1, attic - 1, (22,), d - 14)  # the landing is behind it
    stairs(b, split + 2, d - 12, FLOOR, ceiling)
    # kitchen
    stove(b, WALL, FLOOR, back - 11)
    b.box(5, FLOOR - 1, 5, split - 3, FLOOR - 1, 18, rug)
    table(b, 9, FLOOR, 7, split - 9, 16)
    b.box(12, FLOOR + 8, 11, 13, FLOOR + 8, 12, "china")
    chair(b, 4, FLOOR, 10, "left")
    chair(b, split - 7, FLOOR, 10, "right")
    b.box(split - 9, FLOOR, d - 9, split - 1, FLOOR + 7, d - 4, "wood_y")
    b.box(split - 9, FLOOR + 8, d - 9, split - 1, FLOOR + 8, d - 4, "honey")
    b.box(split - 7, FLOOR + 9, d - 8, split - 4, FLOOR + 10, d - 5, "steel")
    b.box(split - 9, FLOOR + 14, d - 7, split - 1, FLOOR + 14, d - 4, "wood_x")
    for k in range(3):
        b.box(split - 8 + k * 3, FLOOR + 15, d - 6, split - 7 + k * 3, FLOOR + 16, d - 5, ("china", "blue", "red")[k])
    # upstairs
    y = ceiling + 1
    bed(b, WALL + 1, y, 5, cover)
    wardrobe(b, split + 3, y, 4)
    bed(b, w - 14, y, 8, "blue")


# --- the houses ---

def dormer(b, height, x0, x1, z, window_v, kind="slate"):
    """A little gable house on the front slope of a roof with its ridge along x."""
    base = height(z) + 1
    top = base + 11
    middle = (x0 + x1) // 2
    end = b.d // 2

    def slope(x):
        return top - 1 + min(x - x0 + 3, x1 + 3 - x)

    for zz in range(z, end + 1):
        for x in range(x0, x1 + 1):
            side = x in (x0, x0 + 1, x1 - 1, x1)
            if zz > z + 1 and not side:
                continue
            for y in range(height(zz) + 1, slope(x)):
                b.set(x, y, zz, brick_skin(x, y, zz))
    tiles, spots, cap = ROOFS[kind]
    for zz in range(z - 3, end + 1):
        for x in range(x0 - 3, x1 + 4):
            for y in (slope(x), slope(x) + 1):
                if y > height(zz) + 1:
                    ridge = slope(x) >= slope(middle)
                    b.set(x, y, zz, cap if ridge else spots if noise(x, zz // 2, 6) < 0.07 else tiles["z"])
    for y in range(base + window_v, base + window_v + 8):
        for x in range(x0 + 3, x1 - 2):
            for zz in (z, z + 1):
                b.set(x, y, zz, None)
    b.pane(x0 + 3, base + window_v, z + 1, x1 - 3, base + window_v + 7, z + 1)
    b.box(x0 + 2, base + window_v - 1, z - 1, x1 - 2, base + window_v - 1, z, "stone_trim")
    b.box(x0 + 2, base + window_v + 8, z, x1 - 2, base + window_v + 8, z, "brick_dark")


def town_house():
    w, d, ceiling, attic = 62, 52, 27, 48
    b = Build("town_house", (w, 94, d), margin=(7, 7), seed=21)
    b.cut, b.reach = ceiling, 34
    shell(b, attic, brick_skin, base=7)
    two_rooms(b, ceiling, attic, 26, 36)
    height = roof(b, -3, -4, w + 2, d + 3, attic, "slate", over=4)
    under_roof(b, height, attic + 1, brick_skin)
    belt(b, 29, 30, "brick_dark")
    quoins(b, 0, attic + 1)
    gutters(b, -3, -4, w + 2, d + 3, attic, pipe=6)
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))
    look = dict(thickness=WALL, shutters=5)
    for side, us in ((front, (13, 40)), (back, (13, 40))):
        for u in us:
            side.window(u, 34, 9, 11, **look)
            brick_lintel(side, u, 45, 9)
    for side, us in ((front, (13,)), (back, (40,))):
        for u in us:
            side.window(u, 12, 9, 11, **look)
            brick_lintel(side, u, 23, 9)
    for side in (left, right):
        side.window(w // 2 - 9, 56, 6, 9, WALL)
        brick_lintel(side, w // 2 - 9, 65, 6)
    left.window(30, 34, 8, 11, **look)
    brick_lintel(left, 30, 45, 8)
    front.opening(39, FLOOR, 11, 20, WALL, "stone_trim", lintel=2)
    b.box(40, FLOOR, -1, 49, FLOOR + 3, -1, None)
    b.box(39, FLOOR, -1, 49, FLOOR + 3, 2, None)
    steps(b, 38, 50)
    b.part(door("front_door", 11, 20, "panel"), (39, FLOOR, 1.5))
    dormer(b, height, 24, 37, 4, 2)
    chimney(b, WALL, 36, WALL + 7, 43, 91)
    flashing(b, height, WALL, 36, WALL + 7, 43)
    b.save()


def plaster_house():
    w, d, ceiling, attic = 60, 50, 27, 47
    b = Build("plaster_house", (w, 90, d), margin=(7, 7), seed=22)
    b.cut, b.reach = ceiling, 34
    shell(b, attic, plaster_skin, base=6)
    two_rooms(b, ceiling, attic, 24, 34, cover="rug", rug="blue")
    height = roof(b, -3, -4, w + 2, d + 3, attic, "tile", over=4, holes=((42, 9, 6, 4),))
    under_roof(b, height, attic + 1, plaster_skin)
    gutters(b, -3, -4, w + 2, d + 3, attic, pipe=1)
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))
    for side in (front, back, left, right):
        side.stains(70, 7, attic)
    for side in (left, right):
        side.stains(20, attic, attic + 20)
        side.patch(9, 52, 9, 6)
        side.patch(38, 33, 10, 7)
    for side, spots in ((front, ((3, 7, 14, 8, 1), (34, 7, 10, 5, 1), (57, 7, 12, 11, 1), (29, 30, 11, 6, 1), (31, 42, 9, 4, -1))),
                        (back, ((4, 7, 16, 9, 1), (56, 7, 12, 6, 1), (29, 38, 9, 7, 0))),
                        (left, ((4, 7, 14, 7, 1), (46, 7, 14, 12, 1), (16, 30, 10, 7, 0))),
                        (right, ((3, 7, 16, 12, 1), (46, 7, 15, 9, 1), (22, 14, 9, 6, 0)))):
        for u, v, wide, tall, point in spots:
            side.patch(u, v, wide, tall, point=point)
    belt(b, 28, 29, "timber_")
    look = dict(thickness=WALL, shutters=5)
    for u in (12, 39):
        front.window(u, 34, 9, 10, **look)
        flower_box(front, u - 1, 31, 11)
    for u in (11, 40):
        back.window(u, 34, 9, 10, **look)
    front.window(11, 12, 11, 11, **look)
    back.window(40, 12, 9, 11, **look)
    for side in (left, right):
        side.window(d // 2 - 3, 55, 6, 9, WALL)
    left.window(30, 13, 8, 10, **look)
    right.window(12, 34, 8, 10, **look)
    left.window(30, 34, 8, 10, **look)
    front.opening(38, FLOOR, 11, 20, WALL, "timber_y", lintel=2)
    b.box(38, FLOOR, -1, 48, FLOOR + 2, 2, None)
    steps(b, 37, 49)
    b.part(door("front_door", 11, 20, "glazed"), (38, FLOOR, 1.5))
    chimney(b, WALL, 34, WALL + 6, 40, 86)
    flashing(b, height, WALL, 34, WALL + 6, 40)
    b.save()


def cottage():
    """One storey, its gable to the street."""
    w, d, ceiling = 48, 56, 26
    b = Build("cottage", (w, 66, d), margin=(8, 7), seed=23)
    b.cut, b.reach = ceiling, 34
    shell(b, ceiling, plaster_skin, base=6)
    storey(b, ceiling)
    height = roof(b, -4, -3, w + 3, d + 2, ceiling, "tile", ridge="z", over=3)
    under_roof(b, height, ceiling + 1, plaster_skin, ridge="z")
    gutters(b, -4, -3, w + 3, d + 2, ceiling, ridge="z", pipe=3)
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))
    for side in (front, back, left, right):
        side.stains(46, 7, ceiling)
    for side in (front, back):
        side.stains(26, ceiling, ceiling + 18)
        side.patch(12, 30, 8, 5)
        side.patch(35, 32, 7, 5)
        side.patch(3, 7, 13, 9, point=1)
        side.patch(45, 7, 14, 8, point=1)
    for side in (left, right):
        side.patch(4, 7, 14, 9, point=1)
        side.patch(51, 7, 14, 11, point=1)
        side.patch(29, 19, 8, 5, point=-1)
    front.window(28, 12, 10, 10, WALL, shutters=5, trim="timber_u")
    front.window(w // 2 - 3, 34, 6, 8, WALL)
    back.window(w // 2 - 3, 34, 6, 8, WALL)
    back.window(8, 12, 8, 10, WALL, shutters=4)
    back.window(32, 12, 8, 10, WALL, shutters=4)
    for z in (10, 43):
        left.window(d - 8 - z, 12, 8, 10, WALL, shutters=4)
        right.window(z, 12, 8, 10, WALL, shutters=4)
    front.opening(10, FLOOR, 10, 19, WALL, "timber_y", lintel=2)
    b.box(10, FLOOR, -1, 19, FLOOR + 2, 2, None)
    steps(b, 9, 20)
    b.part(door("front_door", 10, 19, "panel"), (10, FLOOR, 1.5))
    chimney(b, w - 10, 34, w - 4, 40, 62)
    for z in range(33, 42):
        for x in (w - 11, w - 3):
            b.set(x, height(x) + 2, z, "stone_trim")
    b.box(w - 11, height(w - 11) + 2, 33, w - 3, height(w - 3) + 2, 33, "stone_trim")
    # one room and a chamber behind a wall
    b.box(WALL, FLOOR, 31, w - 4, ceiling - 1, 32, "plaster_room")
    b.clear(10, FLOOR, 31, 19, FLOOR + 19, 32)
    for x in (9, 20):
        b.box(x, FLOOR, 31, x, FLOOR + 20, 32, "wood_y")
    b.box(9, FLOOR + 20, 31, 20, FLOOR + 20, 32, "wood_x")
    b.box(24, FLOOR - 1, 9, 40, FLOOR - 1, 22, "rug")
    table(b, 27, FLOOR, 12, 37, 19)
    chair(b, 22, FLOOR, 14, "left")
    chair(b, 39, FLOOR, 14, "right")
    b.box(29, FLOOR + 8, 14, 30, FLOOR + 8, 15, "china")
    b.box(w - 11, FLOOR, 24, w - 4, FLOOR + 6, 30, "brick")
    b.box(w - 11, FLOOR + 7, 24, w - 4, FLOOR + 7, 30, "iron")
    b.box(w - 11, FLOOR + 2, 26, w - 11, FLOOR + 4, 28, "ember")
    bed(b, WALL, FLOOR, 33)
    wardrobe(b, 24, FLOOR, d - 8)
    b.box(4, FLOOR, 18, 8, FLOOR + 5, 27, "wood_z")
    b.save()


def farmhouse():
    """Long, low and white, with a chimney at each end."""
    w, d, ceiling = 80, 44, 25
    b = Build("farmhouse", (w, 60, d), margin=(9, 7), seed=24)
    b.cut, b.reach = ceiling, 34
    shell(b, ceiling, white_skin, base=6)
    storey(b, ceiling)
    height = roof(b, -3, -4, w + 2, d + 3, ceiling, "shingle", over=4)
    under_roof(b, height, ceiling + 1, white_skin)
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))
    for side in (front, back, left, right):
        side.stains(24, 7, ceiling)
    front.patch(4, 7, 9, 5, "stone", point=1)
    front.patch(56, 7, 9, 4, "stone", point=1)
    back.patch(30, 7, 11, 6, "stone", point=1)
    left.patch(40, 7, 9, 8, "stone", point=1)
    right.patch(4, 7, 9, 8, "stone", point=1)
    look = dict(thickness=WALL, shutters=4, trim="timber_u")
    for u in (12, 58):
        front.window(u, 12, 10, 9, **look)
        flower_box(front, u, 9, 10)
        back.window(u, 12, 10, 9, **look)
    for side in (left, right):
        side.window(d // 2 - 3, 32, 6, 7, WALL, trim="timber_u")
    left.window(6, 12, 7, 9, **look)
    right.window(31, 12, 7, 9, **look)
    front.opening(35, FLOOR, 10, 19, WALL, "timber_y", lintel=2)
    b.box(35, FLOOR, -1, 44, FLOOR + 2, 2, None)
    steps(b, 34, 45)
    b.part(door("front_door", 10, 19, "boards"), (35, FLOOR, 1.5))
    back.opening(35, FLOOR, 10, 19, WALL, "timber_y", lintel=2)
    b.box(35, FLOOR, d - 3, 44, FLOOR + 2, d, None)
    b.box(35, FLOOR - 1, d - 3, 44, FLOOR - 1, d - 1, "stone_trim")
    b.box(34, 0, d + 1, 45, 1, d + 3, "stone_light")
    b.part(door("back_door", 10, 19, "boards"), (35, FLOOR, d - 1.5))
    for x0 in (WALL, w - 11):
        chimney(b, x0, 18, x0 + 7, 25, 58, "stone")
        for z in range(17, 27):
            for x in (x0 - 1, x0 + 8):
                b.set(x, height(z) + 2, z, "stone_trim")
        b.box(x0 - 1, height(17) + 2, 17, x0 + 8, height(17) + 2, 17, "stone_trim")
        b.box(x0 - 1, height(26) + 2, 26, x0 + 8, height(26) + 2, 26, "stone_trim")
    # hearths under the chimneys, and three rooms
    for x0, x1, open_x in ((WALL, WALL + 9, WALL + 9), (w - 13, w - 4, w - 13)):
        b.box(x0, FLOOR, 15, x1, FLOOR + 14, 28, "stone")
        low, high = sorted((open_x, open_x + (-5 if open_x < 20 else 5)))
        b.clear(low, FLOOR, 18, high, FLOOR + 7, 25)
        b.box(low, FLOOR, 19, high, FLOOR, 24, "ember" if x0 == WALL else "soot")
        b.box(open_x, FLOOR + 8, 15, open_x, FLOOR + 9, 28, "timber_z")
    partition(b, 27, FLOOR, ceiling - 1, (8,))
    partition(b, 51, FLOOR, ceiling - 1, (8,))
    table(b, 14, FLOOR, 30, 24, 37)
    b.box(14, FLOOR + 4, 27, 24, FLOOR + 4, 28, "wood_x")
    b.box(14, FLOOR, 27, 14, FLOOR + 3, 28, "dark_y")
    b.box(24, FLOOR, 27, 24, FLOOR + 3, 28, "dark_y")
    b.box(18, FLOOR + 8, 32, 20, FLOOR + 9, 34, "zinc")
    bed(b, 55, FLOOR, 20, "blue")
    b.box(56, FLOOR, 4, 65, FLOOR + 5, 8, "wood_y")
    crate(b, 29, FLOOR, 29, 34, FLOOR + 5, 35)
    b.box(46, FLOOR, 33, 50, FLOOR + 13, 40, "wood_y")
    b.box(33, FLOOR - 1, 6, 46, FLOOR - 1, 20, "rug")
    # firewood under a small roof at the right wall
    for z in range(6, 27):
        for y in range(0, 9):
            for x in range(w + 1, w + 6):
                b.set(x, y, z, "bark" if x < w + 5 or noise(z + y // 2, y, 3) < 0.3 else "log_end")
    for z in (4, 28):
        b.box(w + 5, 0, z, w + 6, 13, z + 1, "timber_y")
    for x in range(w, w + 8):
        b.box(x, 17 - (x - w) // 2, 3, x, 18 - (x - w) // 2, 30, "barn_x")
    b.box(w + 5, 14, 4, w + 6, 14, 29, "timber_z")
    b.save()


# --- the ruin ---

def settle(b, reach):
    """Removes what would fall: the same rule as VoxelGrid.unsupported() in the game."""
    nx, layer = b.nx, b.nx * b.nz
    cells, held = b.cells, bytearray(len(b.cells))
    now = [i for i in range(layer) if cells[i]]
    for i in now:
        held[i] = 1
    for _ in range(reach + 1):
        k = 0
        while k < len(now):  # up for free, also one voxel aside
            i = now[k]
            k += 1
            up = i + layer
            if up >= len(cells):
                continue
            for step in (0, 1, -1, nx, -nx):
                j = up + step
                if cells[j] and cells[i + step] and not held[j]:
                    held[j] = 1
                    now.append(j)
        after = []
        for i in now:
            for step in (1, -1, nx, -nx, -layer):
                j = i + step
                if j >= 0 and cells[j] and not held[j]:
                    held[j] = 1
                    after.append(j)
        now = after
    loose = 0
    for i, value in enumerate(cells):
        if value and value != PANE and not held[i]:
            cells[i] = 0
            loose += 1
    return loose


def heap(b, cx, cz, radius, tall, names, seed, low=0):
    """Rubble: lumps of what fell down, highest in the middle."""
    for z in range(-b.mz + 2, b.d + b.mz - 2):
        for x in range(-b.mx + 2, b.w + b.mx - 2):
            far = (((x - cx) ** 2 + (z - cz) ** 2) ** 0.5) / radius
            far += (noise(x // 5, z // 5, seed) - 0.5) * 0.5
            if far >= 1:
                continue
            top = round(tall * (1 - far) ** 1.2 + noise(x // 3, z // 3, seed + 1) * 2.6 - 0.8)
            for y in range(low, top + 1):
                if b.get(x, y, z) == 0:
                    b.set(x, y, z, names[int(noise(x // 3, y // 2, z // 3, seed) * len(names))])


def beam(b, x, y, z, dx, dy, dz, long, name):
    """A fallen beam, two voxels thick."""
    for i in range(long):
        at = [round(p + i * s) for p, s in ((x, dx), (y, dy), (z, dz))]
        for ox in (0, 1):
            for oy in (0, 1):
                if at[1] + oy >= 0:
                    b.set(at[0] + ox, at[1] + oy, at[2] + (0 if dx else ox), name)


def ruin():
    """Two storeys; the front right corner and most of the roof are gone."""
    w, d, ceiling, attic = 62, 52, 27, 47
    b = Build("ruin", (w, 86, d), margin=(17, 17), seed=25)
    b.cut, b.reach = ceiling - 1, 34

    def far(x, z):
        return ((w - 1 - x) ** 2 + z ** 2) ** 0.5

    def stands(x, y, z):  # steps down towards the lost corner
        r = far(x, z) + (noise(x // 5, z // 5, 7) - 0.5) * 7
        step = 5
        return y <= 4 + int(max(0.0, r - 15) * 1.02 / step) * step + (noise(x // 3, z // 3, y // 40, 8) - 0.4) * 4

    shell(b, attic, dirty_skin, base=6)
    storey(b, ceiling)
    storey(b, attic)
    partition(b, 28, FLOOR, ceiling - 1, (9,))
    partition(b, 28, ceiling + 1, attic - 1, (9,))
    b.box(8, FLOOR - 1, 8, 22, FLOOR - 1, 24, "rug")
    table(b, 12, FLOOR, 12, 20, 20)
    chair(b, 8, FLOOR, 14, "left")
    stove(b, WALL, FLOOR, 25)
    bed(b, WALL + 1, ceiling + 1, 8)
    crate(b, 20, ceiling + 1, d - 10, 26, ceiling + 6, d - 5)
    b.box(36, FLOOR, d - 9, 46, FLOOR + 7, d - 4, "wood_y")
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))
    sides = (front, back, left, right)
    for side, spots in ((front, ((4, 7, 15, 9, 1), (31, 7, 14, 8, 1), (8, 27, 14, 7, 0), (29, 30, 12, 8, 0))),
                        (back, ((6, 7, 18, 11, 1), (50, 7, 16, 9, 1), (31, 28, 16, 9, 0), (56, 38, 10, 7, 0))),
                        (left, ((4, 7, 15, 12, 1), (45, 7, 15, 9, 1), (25, 28, 14, 8, 0), (40, 50, 10, 7, 0))),
                        (right, ((38, 7, 18, 11, 1), (46, 28, 10, 8, 0)))):
        for u, v, wide, tall, point in spots:
            side.patch(u, v, wide, tall, point=point)
    # empty window holes: no glass is left, one shutter hangs on
    for side, holes in ((front, ((9, 34), (36, 34))), (back, ((13, 12), (13, 34), (40, 12), (40, 34))),
                        (left, ((31, 12), (31, 34))), (right, ((31, 12), (31, 34)))):
        for u, v in holes:
            side.box(u, v, 0, u + 8, v + 10, WALL - 1, None)
            side.box(u - 1, v + 11, 0, u + 9, v + 12, 0, "stone_trim")
            side.box(u - 1, v - 1, -1, u + 9, v - 1, 0, "stone_trim")
            side.box(u, v, 1, u, v + 10, 1, "timber_y")
            side.box(u + 8, v, 1, u + 8, v + 10, 1, "timber_y")
            side.box(u, v + 10, 1, u + 8, v + 10, 1, "timber_u")
    front.box(4, 34, -1, 8, 44, -1, "shutter")
    front.box(4, 36, -1, 8, 36, -1, "brace")
    front.box(4, 42, -1, 8, 42, -1, "brace")
    front.opening(12, FLOOR, 10, 20, WALL, "stone_trim", lintel=2)
    b.box(12, FLOOR, -1, 21, FLOOR + 2, 2, None)
    steps(b, 11, 22)
    quoins(b, 0, attic + 1)
    height = roof(b, -3, -4, w + 2, d + 3, attic, "slate", over=4, rafters=8,
                  keep=lambda x, z: far(x, z) + 9 * noise(x // 3, z // 2, 3) > 66 and z > 17 + 5 * noise(x // 3, 2) or
                  x < 9 + 7 * noise(z // 3, 5))
    under_roof(b, height, attic + 1, dirty_skin)
    chimney(b, WALL, 35, WALL + 7, 42, 82)
    flashing(b, height, WALL, 35, WALL + 7, 42)
    # now break it
    wooden = {INDEX[n] for n in PALETTE if n.startswith(("timber", "floor"))}
    for y in range(FLOOR, b.h):
        for z in range(-6, d + 6):
            for x in range(-5, w + 5):
                value = b.get(x, y, z)
                if not value or stands(x, y, z):
                    continue
                r = far(x, z)
                if y in (ceiling, attic) and WALL <= x < w - WALL and WALL <= z < d - WALL:  # floors reach further
                    if r > (27 if y == ceiling else 47) + 6 * noise(x // 2, 5 + y):
                        continue
                    if x % 8 < 2 and r > (20 if y == ceiling else 38):  # joists
                        b.set(x, y, z, "timber_z")
                        continue
                if value in wooden and y > attic and r > 40 + 9 * noise(x // 4, 6):
                    continue
                if (x <= WALL + 7 and 34 <= z <= 43) or y > attic + 1 and x < WALL + 1 and stands(x, y - 14, z):
                    continue
                b.set(x, y, z, None)
    for u in range(4, 60, 8):  # joists under the upper floor
        b.box(u, ceiling - 1, WALL, u + 1, ceiling - 1, d - 4, lambda x, y, z: "timber_z" if b.get(x, ceiling, z) else NAMES.get(b.get(x, y, z)))
    debris = ("brick", "brick", "brick_dark", "stone", "plaster_stain", "plaster_dark", "stone_light", "brick", "slate_rust")
    heap(b, w - 5, 4, 25, 13, debris, 31)
    heap(b, w - 14, 30, 13, FLOOR + 5, debris, 41)
    heap(b, 26, 14, 9, FLOOR + 3, debris, 51)
    beam(b, w - 22, 6, 2, 0.75, 0.32, 0.45, 24, "timber_x")
    beam(b, w + 3, 3, -9, -0.5, 0.45, 0.7, 24, "dark_z")
    beam(b, w - 26, 5, 24, 0.8, 0.25, -0.5, 20, "timber_x")
    beam(b, w + 6, 2, 6, -0.3, 0.55, 0.7, 20, "timber_z")
    for _ in range(26):  # stray stones around
        x, z = b.rng.randrange(18, w + 13), b.rng.randrange(-13, 26)
        if (x > w + 1 or z < -3) and not b.get(x, 0, z):
            b.box(x, 0, z, x + b.rng.randrange(1, 3), b.rng.randrange(1, 2), z + 1, b.rng.choice(debris))
    print("  fell down:", settle(b, b.reach - 8))
    b.save()


# --- the church ---

def arch(side, u, v, wide, tall, thickness, trim="stone_trim", pane=True, sill=True, back=None, deep=0):
    """A pointed opening with a frame; `u` is its left edge, `tall` includes the point. Starts `deep` voxels in the wall."""
    half, rise = wide / 2, wide * 0.866

    def inside(du, dv):
        if not (0 <= dv < tall and 0 <= du < wide):
            return False
        up = dv + 0.5 - (tall - rise)
        return up <= 0 or abs(du + 0.5 - half) < (wide * wide - up * up) ** 0.5 - half + 0.1

    for dv in range(tall + 1):
        for du in range(-1, wide + 1):
            if inside(du, dv):
                side.box(u + du, v + dv, deep, u + du, v + dv, deep + thickness - 1, None)
    if pane:
        kept = {}
        for dv in range(tall):
            for du in range(wide):
                if not inside(du, dv):
                    kept[(du, dv)] = side.get(u + du, v + dv, deep + 1)
        side.pane(u, v, u + wide - 1, v + tall - 1, deep + 1)
        for (du, dv), value in kept.items():
            side.set(u + du, v + dv, deep + 1, NAMES.get(value))
    for dv in range(tall + 2):
        for du in range(-2, wide + 2):
            if not inside(du, dv) and any(inside(du + i, dv + j) for i in (-1, 0, 1) for j in (-1, 0)):
                side.box(u + du, v + dv, deep - 1, u + du, v + dv, deep, trim)
    if sill:
        side.box(u - 2, v - 1, deep - 1, u + wide + 1, v - 1, deep, trim)


def buttress(b, x0, z0, x1, z1, falls, top):
    """Two steps of masonry leaning on a wall; `falls` is the way it leans: left, right, front or back."""
    dx, dz = {"left": (-1, 0), "right": (1, 0), "front": (0, -1), "back": (0, 1)}[falls]
    long = (x1 - x0 if dx else z1 - z0) + 1

    def piece(i):  # i-th slice from the wall
        if dx:
            x = x0 + i if dx > 0 else x1 - i
            return x, z0, x, z1
        z = z0 + i if dz > 0 else z1 - i
        return x0, z, x1, z

    for i in range(long):
        a, c, e, f = piece(i)
        high = top - i if i < long // 2 else top * 3 // 5 - (i - long // 2)
        b.box(a, 0, c, e, high, f, stone_skin)
        b.box(a, high, c, e, high, f, "stone_trim")


def church():
    """A nave with a slate roof behind a bell tower; the front door is in the porch of the tower."""
    w, d, eaves = 60, 124, 36
    b = Build("church", (w, 150, d), margin=(9, 8), seed=26)
    b.cut, b.reach = eaves - 1, 34
    t0, t1, tz0, tz1 = 16, 43, 7, 34       # the tower
    n0 = 15                                # the front wall of the nave
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))

    # ground: a plinth, floor tiles inside
    b.box(-1, 0, n0 - 1, w, FLOOR - 1, d, "stone")
    b.box(t0 - 1, 0, tz0 - 1, t1 + 1, FLOOR - 1, tz1, "stone")
    b.box(3, FLOOR - 1, n0 + 3, w - 4, FLOOR - 1, d - 4, "floor_tile")
    b.box(3, 0, n0 + 3, w - 4, FLOOR - 2, d - 4, "earth")

    def nave_skin(x, y, z):
        return stone_skin(x, y, z) if min(x, w - 1 - x, z - n0, d - 1 - z) < 2 else "plaster_room"

    for x0, z0, x1, z1 in ((0, n0, w - 1, n0 + 2), (0, d - 3, w - 1, d - 1), (0, n0, 2, d - 1), (w - 3, n0, w - 1, d - 1)):
        b.box(x0, FLOOR, z0, x1, eaves, z1, nave_skin)
    # the roof of the nave with three holes
    roof_at = (-3, n0 + 1, w + 2, d - 2)

    height = roof(b, *roof_at, eaves - 1, "slate", ridge="z", over=2, rafters=9,
                  holes=((58, 12, 8, 6), (92, 41, 9, 8), (101, 47, 5, 4), (77, 25, 5, 3)))
    for z0, z1 in ((n0, n0 + 2), (d - 3, d - 1)):
        for x in range(w):
            for z in range(z0, z1 + 1):
                for y in range(eaves, height(x) + 1):
                    b.set(x, y, z, nave_skin(x, y, z))
    for x in (0, 1, 2):
        for xx in (x, w - 1 - x):
            b.box(xx, eaves, n0, xx, height(xx) - 1, d - 1, nave_skin)
    for z0, z1 in ((n0 - 1, n0 + 2), (d - 3, d)):  # coping on both gables
        for x in range(-4, w + 4):
            y = height(min(max(x, -3), w + 2))
            b.box(x, y - (1 if 0 <= x < w else 0), z0, x, y + 3, z1, "stone_trim")
        for x in (-4, w):
            b.box(x, eaves - 4, z0, x + 3, eaves - 1, z1, "stone_trim")
    b.box(w // 2 - 2, height(w // 2) + 4, d - 2, w // 2 + 1, height(w // 2) + 6, d, "stone_trim")
    b.box(w // 2 - 1, height(w // 2) + 7, d - 1, w // 2, height(w // 2) + 12, d - 1, "stone_trim")
    b.box(w // 2 - 3, height(w // 2) + 9, d - 1, w // 2 + 2, height(w // 2) + 10, d - 1, "stone_trim")
    for z in range(52, d - 8, 18):  # tie beams
        b.box(3, eaves + 1, z, w - 4, eaves + 2, z + 1, "timber_x")
        b.box(w // 2 - 1, eaves + 3, z, w // 2, height(w // 2) - 1, z + 1, "timber_y")
    # tower
    belfry, crown = 76, 98

    def tower_skin(x, y, z):
        return stone_skin(x, y, z) if min(x - t0, t1 - x, z - tz0, tz1 - z) < 2 or y > eaves else "plaster_room"

    b.clear(t0 + 3, eaves, tz0 + 3, t1 - 3, crown, tz1 - 3)
    for x0, z0, x1, z1 in ((t0, tz0, t1, tz0 + 2), (t0, tz1 - 2, t1, tz1), (t0, tz0, t0 + 2, tz1), (t1 - 2, tz0, t1, tz1)):
        b.box(x0, FLOOR, z0, x1, crown, z1, tower_skin)
    b.clear(t0 + 3, FLOOR, tz0 + 3, t1 - 3, eaves - 1, tz1 - 3)
    b.box(t0 + 3, FLOOR - 1, tz0 + 3, t1 - 3, FLOOR - 1, tz1, "floor_tile")
    for y in (eaves, belfry - 1):
        b.box(t0 + 3, y, tz0 + 3, t1 - 3, y, tz1 - 3, "floor_x")
    for y0, y1, out in ((58, 59, 1), (belfry - 3, belfry - 2, 1), (belfry - 1, belfry - 1, 2), (crown - 1, crown, 1)):
        b.box(t0 - out, y0, tz0 - out, t1 + out, y1, tz1 + out, lambda x, y, z: "stone_trim" if not (t0 <= x <= t1 and tz0 <= z <= tz1) else NAMES.get(b.get(x, y, z)))
    for x in (t0 - 1, t1):  # corners of dressed stone
        for y in range(0, crown + 1):
            odd = y // 4 % 2
            name = "stone_light" if y % 4 == 3 else "stone_trim"
            for z, sign in ((tz0 - 1, 1), (tz1 + 1, -1)):
                if sign < 0 and y < 70:
                    continue
                cx, ex = (t0 - 1, 1) if x < t0 else (t1 + 1, -1)
                for i in range(6 if odd else 3):
                    b.set(cx + i * ex, y, z, name)
                for i in range(3 if odd else 6):
                    b.set(cx, y, z + i * sign, name)
    # openings of the tower: drawn on walls of its own
    tower = Tower(b, t0, t1, tz0, tz1)
    for which in ("front", "back", "left", "right"):
        arch(tower.side(which), 9, belfry + 3, 10, 17, 3, pane=False)
    arch(tower.side("front"), 11, 42, 6, 13, 3)
    for which in ("left", "right"):
        arch(tower.side(which), 11, 62, 6, 10, 3, pane=False)
        tower.side(which).box(13, 62, 1, 14, 70, 1, "stone_trim")
    tower.side("front").box(13, 62, 0, 14, 69, 0, "dark")
    # the bell
    bx, bz = (t0 + t1) // 2, (tz0 + tz1) // 2
    b.box(t0 + 3, belfry + 20, bz, t1 - 3, belfry + 21, bz + 1, "timber_x")
    for k, r in enumerate((4.6, 4.0, 3.4, 3.2, 3.0, 2.8, 2.2, 1.4)):
        for x in range(bx - 4, bx + 6):
            for z in range(bz - 4, bz + 6):
                if ((x - bx - 0.5) ** 2 + (z - bz - 0.5) ** 2) ** 0.5 <= r:
                    b.set(x, belfry + 10 + k, z, "brass")
    b.box(bx, belfry + 18, bz, bx + 1, belfry + 19, bz + 1, "iron")
    b.box(bx, belfry + 8, bz, bx + 1, belfry + 9, bz + 1, "iron")
    # the pointed roof
    steep = 36
    for k in range(steep):
        out = 3 - k if k < 2 else 2 - (k * 17) // steep
        x0, x1, z0, z1 = t0 - out, t1 + out, tz0 - out, tz1 + out
        for x in range(x0, x1 + 1):
            for z in range(z0, z1 + 1):
                edge = min(x - x0, x1 - x, z - z0, z1 - z)
                if edge > (3 if k < 3 else 1):
                    continue
                name = "slate_x" if min(z - z0, z1 - z) <= min(x - x0, x1 - x) else "slate_z"
                if noise(x // 2, k, z // 2, 6) < 0.05:
                    name = "slate_rust"
                b.set(x, crown + 1 + k, z, name)
    tip = crown + 1 + steep
    b.box(bx, tip - 3, bz, bx + 1, tip + 10, bz + 1, "iron")
    b.box(bx - 3, tip + 5, bz, bx + 4, tip + 6, bz + 1, "iron")
    # the porch in front of the tower
    p0, p1 = 20, 39
    b.box(p0, 0, 0, p1, 22, tz0 - 1, stone_skin)
    b.box(p0 - 1, 0, -1, p1 + 1, FLOOR - 1, tz0 - 1, "stone")
    for x in range(p0 - 2, p1 + 3):
        y = 21 + min(x - p0 + 2, p1 + 2 - x)
        if p0 <= x <= p1:
            b.box(x, 22, 0, x, y, tz0 - 1, stone_skin)
        b.box(x, y, 1, x, y + 1, tz0 - 1, "slate_z")
        b.box(x, y - (1 if p0 <= x <= p1 else 0), -1, x, y + 2, 0, "stone_trim")
    porch = Tower(b, p0, p1, 0, 40)
    arch(porch.side("front"), 3, FLOOR, 14, 26, tz0 + 3, pane=False, sill=False)
    b.box(p0 + 3, FLOOR - 1, 0, p1 - 3, FLOOR - 1, tz0 + 2, "stone_trim")
    b.box(p0 + 3, FLOOR + 20, tz0, p1 - 3, FLOOR + 21, tz0, "timber_x")
    b.pane(p0 + 5, FLOOR + 22, tz0, p1 - 5, FLOOR + 23, tz0)
    for x in (p0 + 3, p0 + 4, p1 - 4, p1 - 3):
        b.box(x, FLOOR + 22, tz0, x, FLOOR + 23, tz0, "timber_x")
    b.box(p0 - 1, 0, -5, p1 + 1, 0, -2, "stone_light")
    b.box(p0, 0, -3, p1, 2, -2, "stone_light")
    b.box(p0, 1, -5, p1, 1, -4, "stone_light")
    b.part(double_door("front_door", 14, 20), (p0 + 3, FLOOR, tz0 + 0.5))
    # from the tower into the nave
    inner = Tower(b, t0, t1, 0, tz1)
    arch(inner.side("back"), 7, FLOOR, 14, 26, 3, pane=False, sill=False)
    # windows and buttresses
    spots = (47, 69, 91)
    for side, length in ((left, d), (right, d)):
        for z in spots:
            u = z if side is right else d - z - 9
            arch(side, u, 12, 9, 19, 3)
            side.box(u + 4, 12, 0, u + 4, 25, 0, "stone_trim")
    for u in (4, w - 11):
        arch(front, u, 12, 7, 16, 3, deep=n0)
    arch(back, w // 2 - 7, 14, 14, 30, 3)
    for u in (w // 2 - 3, w // 2 + 2):
        back.box(u, 14, 0, u, 35, 0, "stone_trim")
    for z in (39, 61, 83, 105, d - 5):
        buttress(b, -6, z, -1, z + 4, "left", 30)
        buttress(b, w, z, w + 5, z + 4, "right", 30)
    for z in (n0 + 1,):
        buttress(b, -6, z, -1, z + 4, "left", 30)
        buttress(b, w, z, w + 5, z + 4, "right", 30)
    for x in (0, w - 5):
        buttress(b, x, n0 - 6, x + 4, n0 - 1, "front", 30)
        buttress(b, x, d, x + 4, d + 5, "back", 30)
    # inside: pews with an aisle, an altar on a step, rubble under the holes
    b.box(w // 2 - 4, FLOOR - 1, tz1 + 1, w // 2 + 3, FLOOR - 1, 100, "rug")
    for z in range(48, 90, 9):
        for x0, x1 in ((6, w // 2 - 7), (w // 2 + 6, w - 7)):
            if z == 84 and x0 > 20:
                continue
            b.box(x0, FLOOR + 4, z, x1, FLOOR + 4, z + 3, "wood_x")
            b.box(x0, FLOOR + 5, z, x1, FLOOR + 9, z, "wood_x")
            for x in (x0, x1):
                b.box(x, FLOOR, z, x, FLOOR + 10, z + 3, "dark_y")
    b.box(4, FLOOR, 102, w - 5, FLOOR + 1, d - 4, "stone_light")
    b.box(w // 2 - 9, FLOOR + 2, 110, w // 2 + 8, FLOOR + 9, 115, "stone_trim")
    b.box(w // 2 - 10, FLOOR + 10, 109, w // 2 + 9, FLOOR + 10, 116, "linen")
    b.box(w // 2 - 3, FLOOR + 5, 109, w // 2 + 2, FLOOR + 9, 109, "rug")
    for x in (w // 2 - 8, w // 2 + 7):
        b.box(x, FLOOR + 11, 112, x, FLOOR + 14, 112, "linen")
        b.set(x, FLOOR + 15, 112, "ember")
    b.box(w // 2 - 1, FLOOR + 11, 113, w // 2, FLOOR + 19, 113, "brass")
    b.box(w // 2 - 3, FLOOR + 16, 113, w // 2 + 2, FLOOR + 16, 113, "brass")
    b.box(8, FLOOR + 2, 106, 13, FLOOR + 11, 109, "wood_y")
    fallen = ("slate_x", "slate_rust", "stone", "timber_x", "slate_ridge", "slate_x")
    heap(b, 44, 88, 10, FLOOR + 3, fallen, 61, FLOOR)
    heap(b, 14, 58, 7, FLOOR + 1, fallen, 71, FLOOR)
    settle(b, b.reach - 8)
    b.save()


class Tower:
    """Walls of a block in the middle of the grid, so that Side can draw on them."""

    def __init__(self, b, x0, x1, z0, z1):
        self.b, self.box = b, (x0, x1, z0, z1)

    def side(self, which):
        side = Side(self.b, which)
        x0, x1, z0, z1 = self.box
        side.spot = lambda u, v, d: {"front": (x0 + u, v, z0 + d), "back": (x1 - u, v, z1 - d),
                                     "right": (x1 - d, v, z0 + u), "left": (x0 + d, v, z1 - u)}[which]
        return side


def double_door(name, wide, tall):
    """Looks like two leaves, but swings as one."""
    leaf = Build(name, (wide, tall, 1), margin=2)
    leaf.box(0, 0, 0, wide - 1, tall - 1, 0, "shutter")
    half = wide // 2
    leaf.box(half - 1, 0, 0, half, tall - 1, 0, "dark_y")
    for x0 in (1, half + 1):
        for y0, y1 in ((2, 8), (11, tall - 3)):
            for y in range(y0, y1 + 1):
                for x in range(x0, x0 + half - 2):
                    if y in (y0, y1) or x in (x0, x0 + half - 3):
                        leaf.set(x, y, 0, "brace")
    for x in (half - 2, half + 1):
        leaf.box(x, 9, -1, x, 10, -1, "brass")
    leaf.origin = (0, 0, 0.5)
    return leaf


if __name__ == "__main__":
    church()
    town_house()
    plaster_house()
    cottage()
    ruin()
    farmhouse()
