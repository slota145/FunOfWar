"""Buildings of our rear base: barracks, workshop, foreman's hut and storehouse (docs/references/base_buildings.jpg)."""
from voxels import Build, door


def low_roof(b, x0, z0, x1, z1, eaves, name):
    """A roof falling 1 in 2 to both sides, its ridge along z. Returns the height of its lower side."""

    def height(x):
        return eaves + min(x - x0, x1 - x) // 2

    for x in range(x0, x1 + 1):
        for z in range(z0, z1 + 1):
            for y in (height(x), height(x) + 1):
                b.set(x, y, z, name(x, z) if callable(name) else name)
    return height


def awning(b, x0, x1, z0, z1, high, falls, name, posts, step=2):
    """A roof falling away from a wall ("left", "right" or "front") on posts at the given places."""
    span = {"left": x1 - x0, "right": x1 - x0, "front": z1 - z0}[falls]

    def height(x, z):
        far = {"left": x1 - x, "right": x - x0, "front": z1 - z}[falls]
        return high - far // step

    for x in range(x0, x1 + 1):
        for z in range(z0, z1 + 1):
            b.box(x, height(x, z), z, x, height(x, z) + 1, z, name(x, z) if callable(name) else name)
    for x, z in posts:
        b.box(x, 0, z, x + 1, height(x, z) - 1, z + 1, "dark_y")
    return span


def fill_gables(b, height, x0, x1, zs, base, name):
    for x in range(x0, x1 + 1):
        for z in zs:
            for y in range(base, height(x)):
                b.set(x, y, z, name(x, y) if callable(name) else name)


def stilts(b, x0, x1, z0, z1, top):
    """Short posts that carry the floor."""
    count = max(2, (z1 - z0) // 14 + 1)
    for x in (x0, (x0 + x1) // 2 - 1, x1 - 2):
        for k in range(count):
            z = z0 + round(k * (z1 - z0 - 2) / (count - 1))
            b.box(x, 0, z, x + 2, top, z + 2, "dark_y")


def walls(b, x0, z0, x1, z1, base, top, front, side):
    b.box(x0, base, z0, x1, top, z1, front)
    for x in (x0, x1):
        b.box(x, base, z0 + 1, x, top, z1 - 1, side)
    b.clear(x0 + 1, base, z0 + 1, x1 - 1, top, z1 - 1)


def corners(b, x0, z0, x1, z1, base, top, name="beam_y"):
    for x in (x0 - 1, x1 + 1):
        for z in (z0 - 1, z1 + 1):
            b.box(x, base, z, x, top, z, name)
            b.box(x + (1 if x < x0 else -1), base, z, x + (1 if x < x0 else -1), top, z, name)
            b.box(x, base, z + (1 if z < z0 else -1), x, top, z + (1 if z < z0 else -1), name)


def barracks():
    w, d, floor, eaves = 38, 60, 3, 25
    b = Build("barracks", (w, 42, d), margin=7, seed=11)
    b.reach = 32
    b.cut = eaves
    stilts(b, 0, w - 1, 0, d - 1, floor - 2)
    b.box(-1, floor - 1, -1, w, floor, d, "beam_z")
    b.box(1, floor, 1, w - 2, floor, d - 2, "floor_z")
    walls(b, 0, 0, w - 1, d - 1, floor + 1, eaves + 2, "olive_x", "olive_z")
    height = low_roof(b, -4, -4, w + 3, d + 3, eaves, lambda x, z: "olive_x" if (z // 7 + (x > w // 2)) % 3 else "barn_x")
    for x in range(-4, w + 4):  # walls end under the roof
        for z in (0, d - 1):
            if 0 <= x < w:
                b.box(x, eaves, z, x, height(x) - 1, z, "olive_x")
    b.box(w // 2 - 1, height(w // 2) + 2, -4, w // 2, height(w // 2) + 2, d + 3, "beam_z")
    corners(b, 0, 0, w - 1, d - 1, floor + 1, eaves + 1, "olive_y")
    front = b.side("front")
    front.opening(15, floor + 1, 9, 18, 1, frame="beam_y", lintel=2)
    b.part(door("door", 9, 18, "boards", wood="olive"), (15, floor + 1, 0.5))
    b.box(13, 0, -4, 25, 0, -2, "wood_x")
    b.box(13, 1, -3, 25, 2, -2, "wood_x")
    front.box(16, eaves + 3, 0, 22, eaves + 7, 0, None)  # vent
    for v in range(eaves + 3, eaves + 8):
        front.box(16, v, 0, 22, v, 0, "beam_x" if v % 2 else "dark")
    front.box(28, 16, -2, 29, 18, -1, "iron")  # lantern
    front.box(28, 17, -2, 29, 17, -2, "ember")
    for which in ("left", "right"):
        wall = b.side(which)
        for u in (9, 26, 43):
            wall.window(u, floor + 9, 8, 8, 1, shutters=3, trim="beam_u")
        for u in (20, 39):
            wall.box(u, floor + 1, -1, u, eaves, -1, "beam_y")
    # a stove pipe through the roof, crooked as it should be
    b.box(27, eaves - 1, 40, 29, 38, 42, "zinc")
    b.box(26, 39, 38, 30, 40, 42, "zinc")
    b.box(27, floor + 1, 39, 30, floor + 8, 43, "iron")
    b.box(28, floor + 9, 40, 28, eaves, 41, "zinc")
    b.set(27, floor + 4, 41, "ember")
    # bunks along both walls
    for z in (8, 25, 42):
        for x in (2, w - 11) if z < 40 else (2,):
            for y in (floor + 1, floor + 10):
                b.box(x, y + 2, z, x + 8, y + 2, z + 14, "beam_z")
                b.box(x, y + 3, z, x + 8, y + 3, z + 14, "linen")
                b.box(x, y + 4, z, x + 8, y + 4, z + 9, "blanket")
                b.box(x + 2, y + 4, z + 11, x + 6, y + 4, z + 13, "linen")
            for xx in (x, x + 8):
                for zz in (z, z + 14):
                    b.box(xx, floor + 1, zz, xx, floor + 15, zz, "dark_y")
    b.box(16, floor + 1, 30, 22, floor + 1, 52, "rug")
    b.save()


def patchwork(x, z):
    return "rust_x" if (x // 9 * 5 + z // 11 * 3) % 7 in (1, 4) else "sheet_x"


def workshop():
    w, d, eaves = 46, 50, 27
    b = Build("workshop", (w, 58, d), margin=(17, 7), seed=12)
    b.reach = 32
    b.cut = eaves
    b.box(0, 0, 0, w - 1, 0, d - 1, "stone_trim")

    def wall(x, y, z=0):
        return "rust_y" if ((x + z) // 8 * 3 + y // 12 * 2) % 7 in (0, 3) else "sheet_y"

    b.box(0, 1, 0, w - 1, eaves + 2, d - 1, lambda x, y, z: wall(x, y, z))
    b.clear(1, 1, 1, w - 2, eaves + 2, d - 2)
    height = low_roof(b, -4, -4, w + 3, d + 3, eaves, patchwork)
    fill_gables(b, height, 0, w - 1, (0, d - 1), eaves, wall)
    b.box(w // 2 - 1, height(w // 2) + 2, -4, w // 2, height(w // 2) + 2, d + 3, "zinc")
    corners(b, 0, 0, w - 1, d - 1, 0, eaves, "wood_y")
    for z in (1, 24, d - 2):
        b.box(1, eaves - 1, z, w - 2, eaves, z, "dark_x")
        for x in (1, w - 2):
            b.box(x, 1, z, x, eaves - 1, z, "dark_y")
    front = b.side("front")
    # sliding gates on a rail, both pushed aside
    front.box(13, 1, 0, 32, 20, 0, None)
    front.box(2, 21, -1, 43, 22, 0, "iron")
    for u in (3, 33):
        front.box(u, 1, -1, u + 9, 20, -1, "wood_y")
        for v in (1, 2, 10, 11, 19, 20):
            front.box(u, v, -2, u + 9, v, -2, "brace")
        for i in range(8):
            front.box(u + i + 1, 3 + i, -2, u + i + 1, 3 + i, -2, "brace")
            front.box(u + 8 - i, 12 + min(i, 6), -2, u + 8 - i, 12 + min(i, 6), -2, "brace")
    front.box(21, 30, -3, 24, 31, -1, "zinc")  # lamp
    front.box(22, 29, -3, 23, 29, -2, "straw")
    # chimney
    b.box(30, 1, 36, 34, 8, 41, "brick")
    b.box(31, 9, 37, 33, 53, 40, "rust_y")
    b.box(30, 54, 36, 34, 54, 41, "rust_x")
    b.box(31, 55, 37, 33, 55, 40, "rust_x")
    b.box(31, 3, 35, 33, 5, 36, "ember")
    # lean-to with timber and wheels on the right, a small one on the left
    awning(b, w, w + 12, 16, d - 1, 19, "right", patchwork, ((w + 10, 18), (w + 10, d - 4)))
    awning(b, -13, -1, 8, 34, 19, "left", patchwork, ((-12, 10), (-12, 31)))
    for row in range(3):
        b.box(w + 2, row * 2, 28, w + 3 + 6 - row * 2, row * 2 + 1, d - 3, "beam_z")
    b.barrel(-5, 14, r=3.2, tall=9, water=False)
    b.barrel(-6, 27, r=3.2, tall=9, water=True)
    # workbench and tool board outside
    b.box(w + 1, 7, 3, w + 6, 8, 13, "honey")
    for z in (3, 13):
        for x in (w + 1, w + 6):
            b.box(x, 0, z, x, 6, z, "dark_y")
    b.box(w, 12, 3, w, 20, 13, "beam_z")
    for z, y in ((4, 14), (6, 13), (8, 15), (10, 13), (12, 14)):
        b.box(w + 1, y, z, w + 1, 18, z, "steel")
    b.box(w + 3, 9, 6, w + 5, 10, 8, "iron")
    b.box(w + 3, 9, 11, w + 4, 9, 12, "red")
    # inside: bench, vice, shelf, the thing under repair
    b.box(3, 7, d - 9, 24, 8, d - 3, "honey")
    for x in (4, 23):
        for z in (d - 8, d - 4):
            b.box(x, 1, z, x, 6, z, "dark_y")
    b.box(8, 9, d - 7, 11, 11, d - 5, "iron")
    b.box(16, 9, d - 7, 20, 9, d - 5, "steel")
    b.box(3, 16, d - 4, 26, 16, d - 2, "beam_x")
    for x, name in ((5, "red"), (9, "zinc"), (13, "green"), (18, "blue"), (22, "zinc")):
        b.box(x, 17, d - 3, x + 2, 19, d - 2, name)
    b.box(36, 1, 8, 43, 3, 22, "zinc")
    b.box(37, 4, 10, 42, 7, 18, "steel")
    b.box(39, 8, 12, 40, 9, 16, "iron")
    b.save()


def foreman_hut():
    w, d, floor, eaves = 34, 34, 3, 25
    b = Build("foreman_hut", (w, 58, d), margin=(14, 18), seed=13)
    b.reach = 32
    b.origin = (w / 2 + 3, 0, d / 2 - 8)  # the middle with the porch and the planning board
    b.cut = eaves
    stilts(b, 0, w - 1, -13, d - 1, floor - 2)
    b.box(-1, floor - 1, -14, w, floor, d, "beam_x")
    b.box(1, floor, 1, w - 2, floor, d - 2, "floor_x")
    walls(b, 0, 0, w - 1, d - 1, floor + 1, eaves + 2, "paint_x", "paint_z")
    height = low_roof(b, -4, -3, w + 3, d + 3, eaves, lambda x, z: "olive_x" if z // 6 % 2 else "beam_x")
    fill_gables(b, height, 0, w - 1, (0, d - 1), eaves, "paint_x")
    b.box(w // 2 - 1, height(w // 2) + 2, -3, w // 2, height(w // 2) + 2, d + 3, "beam_z")
    corners(b, 0, 0, w - 1, d - 1, floor + 1, eaves + 1, "beam_y")
    front = b.side("front")
    front.opening(13, floor + 1, 9, 18, 1, frame="beam_y", lintel=1)
    b.part(door("door", 9, 18, "boards", wood="wood"), (13, floor + 1, 0.5))
    front.window(3, floor + 8, 6, 9, 1, trim="beam_u")
    front.window(26, floor + 8, 6, 9, 1, trim="beam_u")
    # porch with a railing and steps
    awning(b, -3, w + 2, -16, -4, eaves - 1, "front", "olive_z", ((0, -13), (w - 2, -13)), step=3)
    for x in (0, w - 1):
        for z in range(-13, 0):
            b.set(x, floor + 9, z, "beam_z")
            if z % 3 == 0:
                b.box(x, floor + 1, z, x, floor + 8, z, "beam_y")
    for x0, x1 in ((0, 11), (22, w - 1)):
        b.box(x0, floor + 9, -13, x1, floor + 9, -13, "beam_x")
        for x in range(x0, x1 + 1, 3):
            b.box(x, floor + 1, -13, x, floor + 8, -13, "beam_y")
    b.box(12, 0, -17, 21, 0, -15, "wood_x")
    b.box(12, 1, -16, 21, 2, -15, "wood_x")
    # stove pipe and the aerial
    b.box(7, eaves, 24, 9, 42, 26, "zinc")
    b.box(6, 43, 23, 10, 43, 27, "iron")
    b.box(7, floor + 1, 23, 10, floor + 8, 27, "iron")
    b.box(8, floor + 9, 25, 8, eaves, 25, "zinc")
    b.box(23, height(23) + 2, 20, 23, 55, 20, "iron")
    b.box(20, 50, 20, 26, 50, 20, "iron")
    for x in (20, 26):
        b.box(x, 48, 20, x, 53, 20, "iron")
    # planning board under its own little roof, with a table
    awning(b, w, w + 9, 7, 30, 22, "right", "olive_x", ((w + 7, 8), (w + 7, 28)))
    b.box(w, 8, 11, w, 18, 26, "beam_z")
    b.box(w + 1, 9, 12, w + 1, 17, 25, "dark")
    for z, y, name in ((13, 14, "linen"), (16, 10, "green"), (18, 12, "straw"), (21, 13, "blue"), (23, 10, "linen"), (23, 15, "red")):
        b.box(w + 1, y, z, w + 1, y + 1, z + 1, name)
    b.box(w + 3, 7, 13, w + 6, 7, 23, "honey")
    for z in (13, 23):
        b.box(w + 3, 0, z, w + 3, 6, z, "dark_y")
        b.box(w + 6, 0, z, w + 6, 6, z, "dark_y")
    b.box(w + 4, 8, 16, w + 5, 8, 19, "linen")
    # inside: the desk, a bed for thinking and a kettle on the stove
    b.box(18, floor + 7, 22, 30, floor + 8, 29, "honey")
    for x in (18, 30):
        b.box(x, floor + 1, 23, x, floor + 6, 28, "dark_y")
    b.box(21, floor + 9, 24, 26, floor + 9, 27, "linen")
    b.box(28, floor + 9, 26, 29, floor + 11, 27, "zinc")
    b.box(8, floor + 9, 23, 9, floor + 10, 24, "steel")
    b.box(2, floor + 2, 4, 8, floor + 3, 17, "beam_z")
    b.box(2, floor + 1, 4, 2, floor + 1, 17, "dark_z")
    b.box(8, floor + 1, 4, 8, floor + 1, 17, "dark_z")
    b.box(2, floor + 4, 4, 8, floor + 4, 17, "blanket")
    b.save()


def storehouse():
    w, d, eaves = 42, 52, 27
    b = Build("storehouse", (w, 44, d), margin=8, seed=14)
    b.cut = eaves
    b.reach = 44
    b.box(0, 0, 0, w - 1, 0, d - 1, "earth")
    # closed at the back and halfway along the left side; posts elsewhere
    b.box(0, 1, d - 1, w - 1, eaves, d - 1, "barn_y")
    b.box(0, 1, 22, 0, eaves, d - 1, "barn_y")
    height = low_roof(b, -4, -4, w + 3, d + 3, eaves + 2, "green_x")
    fill_gables(b, height, 0, w - 1, (d - 1,), eaves, "barn_y")
    b.box(w // 2 - 1, height(w // 2) + 2, -4, w // 2, height(w // 2) + 2, d + 3, "zinc")
    zs = (0, 16, 33, d - 4)
    for x in (0, w - 2):
        for z in zs:
            b.box(x, 1, z, x + 1, eaves + 1, z + 1, "dark_y")
            for i in range(1, 6):  # braces along the side
                for zz in (z - i, z + 1 + i):
                    if 0 <= zz <= d - 2:
                        b.box(x, eaves - 7 + i, zz, x, eaves - 6 + i, zz, "dark_y")
        b.box(x, eaves, 0, x + 1, eaves + 3, d - 2, "dark_z")  # the roof rests on it
    b.box(w // 2 - 1, height(w // 2) - 2, 0, w // 2, height(w // 2) - 1, d - 2, "dark_z")
    for z in (0, 16, 33):
        b.box(0, eaves, z, w - 1, eaves + 1, z + 1, "beam_x")
        b.box(w // 2 - 1, eaves + 2, z, w // 2, height(w // 2) - 3, z + 1, "beam_y")
        for i in range(8):
            for x in (w // 2 - 2 - i, w // 2 + 1 + i):
                y = min(eaves + 9 - i, height(x) - 1)
                b.box(x, y - 1, z, x, y, z + 1, "beam_x")
        for i in range(1, 7):
            for x in (1 + i, w - 2 - i):
                b.box(x, eaves - 8 + i, z, x, eaves - 7 + i, z, "dark_y")
    # two racks with boxes and cans
    goods = ("honey", "zinc", "green", "straw", "blanket", "zinc", "honey", "red")
    for rack, x0 in enumerate((3, 21)):
        for level, y in enumerate((3, 10, 17)):
            b.box(x0, y, d - 8, x0 + 16, y, d - 3, "beam_x")
            for k in range(5):
                tall = 2 + (k * 3 + level + rack) % 3
                b.box(x0 + 1 + k * 3, y + 1, d - 7, x0 + 2 + k * 3, y + tall, d - 5, goods[(k + level * 3 + rack * 2) % 8])
        for x in (x0, x0 + 16):
            for z in (d - 8, d - 3):
                b.box(x, 1, z, x, 21, z, "dark_y")
    # crates and sacks around
    for x, z, y, name in ((4, 24, 1, "honey"), (4, 32, 1, "beam_x"), (4, 25, 7, "beam_x"), (32, 38, 1, "honey"), (31, 26, 1, "beam_x")):
        b.box(x, y, z, x + 6, y + 5, z + 5, name)
        for xx in (x, x + 6):
            for zz in (z, z + 5):
                b.box(xx, y, zz, xx, y + 5, zz, "brace")
    for k in range(3):
        b.box(31, 1 + k * 2, 5 + k % 2, 36, 2 + k * 2, 13 - k % 2, "straw" if k % 2 else "rope")
    b.box(32, 1, 18, 34, 5, 19, "green")
    b.box(36, 1, 18, 38, 5, 19, "green")
    b.save()


def armoury():
    """Olive planks, a green metal roof, a brick forge chimney and two workbenches under a canopy."""
    w, d, eaves = 50, 46, 26
    b = Build("armoury", (w, 56, d), margin=(7, 18), seed=15)
    b.reach = 32
    b.cut = eaves
    b.box(0, 0, 0, w - 1, 0, d - 1, "stone_trim")
    walls(b, 0, 0, w - 1, d - 1, 1, eaves + 2, "olive_x", "olive_z")
    height = low_roof(b, -3, -3, w + 2, d + 3, eaves, "green_x")
    fill_gables(b, height, 0, w - 1, (0, d - 1), eaves, "olive_x")
    b.box(w // 2 - 1, height(w // 2) + 2, -3, w // 2, height(w // 2) + 2, d + 3, "zinc")
    corners(b, 0, 0, w - 1, d - 1, 1, eaves + 1, "dark_y")
    front = b.side("front")
    front.opening(20, 1, 10, 19, 1, frame="dark_y", lintel=2)
    b.part(door("door", 10, 19, "boards", wood="wood"), (20, 1, 0.5), (0, 1, 0))
    for u in (4, 38):
        front.window(u, 11, 8, 7, 1, trim="beam_u")
    for which in ("left", "right"):
        b.side(which).window(30, 13, 8, 6, 1, trim="beam_u")
    # the canopy over the two benches
    awning(b, -3, w + 2, -16, -1, eaves - 2, "front", "green_x", ((-1, -15), (w - 1, -15)), step=4)
    b.box(-1, eaves - 8, -15, w, eaves - 7, -14, "dark_x")
    for x0 in (1, 36):
        b.box(x0, 7, -8, x0 + 12, 8, -1, "honey")
        for x in (x0, x0 + 12):
            for z in (-8, -2):
                b.box(x, 0, z, x, 6, z, "dark_y")
        b.box(x0 + 1, 2, -7, x0 + 11, 2, -2, "beam_x")
        b.box(x0 + 2, 3, -6, x0 + 5, 5, -3, "green")
        b.box(x0 + 7, 3, -6, x0 + 10, 4, -3, "zinc")
    b.box(2, 9, -4, 3, 10, -3, "iron")  # vices
    b.box(47, 9, -4, 48, 10, -3, "iron")
    # a board with a rifle over the canopy
    b.box(13, 28, -2, 36, 35, -1, "beam_x")
    b.box(16, 31, -3, 33, 31, -3, "dark")
    b.box(27, 30, -3, 33, 30, -3, "dark")
    b.box(30, 29, -3, 33, 29, -3, "dark")
    b.box(25, 30, -3, 25, 30, -3, "dark")
    b.box(22, 32, -3, 24, 32, -3, "dark")
    # the forge inside with its brick chimney
    b.box(33, 1, 30, 46, 9, 43, "brick")
    b.box(35, 10, 32, 44, 10, 41, "ember")
    b.box(34, 6, 29, 45, 8, 29, "ember")
    b.box(35, 18, 32, 44, 24, 41, "zinc")
    b.box(36, 25, 33, 43, 50, 40, "brick")
    b.box(35, 49, 32, 44, 51, 41, "brick_dark")
    b.box(38, 51, 35, 41, 51, 38, "soot")
    # an anvil, shelves with boxes and spare barrels
    b.box(21, 1, 28, 24, 4, 31, "beam_y")
    b.box(19, 5, 28, 26, 7, 31, "iron")
    for level, y in enumerate((6, 13, 20)):
        b.box(2, y, 8, 7, y, 40, "beam_z")
        for k in range(6):
            b.box(3, y + 1, 9 + k * 5, 6, y + 3 + (k + level) % 2, 12 + k * 5, ("green", "honey", "zinc")[(k + level) % 3])
    for z in (8, 40):
        b.box(7, 1, z, 7, 22, z, "dark_y")
    for k in range(5):
        b.box(10 + k * 3, 1, d - 4, 10 + k * 3, 13 + k % 2 * 2, d - 4, "steel")
    b.barrel(-4, 40, r=2.2, tall=9, water=True)
    b.save()


if __name__ == "__main__":
    barracks()
    workshop()
    foreman_hut()
    storehouse()
    armoury()
