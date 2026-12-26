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


def crate(b, x0, y0, z0, x1, y1, z1, name="pine_x", rim="beam_x"):
    """A box with a frame of battens."""
    b.box(x0, y0, z0, x1, y1, z1, lambda x, y, z: rim if (x in (x0, x1)) + (y in (y0, y1)) + (z in (z0, z1)) > 1 else name)


def sandbags(b, x0, x1, z, rows, long=6):
    """Bags lying along z, one on another like bricks; `rows` lists how many bags each layer has."""
    for row, count in enumerate(rows):
        for k in range(count):
            z0 = z + k * long + row % 2 * long // 2
            z1 = z0 + long - 1

            def bag(x, y, zz):
                ends = (x in (x0, x1)) + (zz in (z0, z1)) + (y % 2)
                if ends == 3:
                    return None
                return "burlap_dark" if zz == z1 or y % 2 == 0 and x in (x0, x1) else "burlap"

            b.box(x0, row * 2, z0, x1, row * 2 + 1, z1, bag)


def picture(side, u, v, d, rows, colors):
    """Letters to voxels, the first row at the top."""
    for r, row in enumerate(rows):
        for c, letter in enumerate(row):
            if letter in colors:
                side.set(u + c, v + len(rows) - 1 - r, d, colors[letter])


def armoury():
    """Olive planks in a timber frame, a green tin roof along the front, a forge with an outside chimney, and two
    workbenches under a canopy (docs/references/armoury.jpg). The game puts a gun rack and a pile of crates outside,
    along the side walls at z = 15..37, and guns on the benches: keep those places free."""
    w, d, eaves = 50, 46, 26
    b = Build("armoury", (w, 58, d), margin=(7, 18), seed=15)
    b.reach = 32
    b.cut = eaves
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))
    b.box(0, 0, 0, w - 1, 0, d - 1, "stone_trim")
    # planks outside, plaster inside, and a course of stones at the foot
    b.box(0, 1, 0, w - 1, eaves + 1, d - 1, lambda x, y, z: "moss_x" if z in (0, d - 1) else "moss_z" if x in (0, w - 1) else "plaster_room")
    b.box(-1, 0, -1, w, 3, d, "cobble")
    b.clear(2, 1, 2, w - 3, eaves + 1, d - 3)
    b.box(2, 0, 2, w - 3, 0, d - 3, "stone_trim")

    def height(z):  # the roof rises 2 in 3
        return eaves + min(z + 3, d + 2 - z) * 2 // 3

    def tin(x, z):
        seam = x in (9, 25, 41) or z in (9, d - 10)
        return "tin_dark" if x % 2 or seam else "tin_light"

    middle = d // 2
    for z in range(-3, d + 3):
        for x in range(-4, w + 4):
            b.box(x, height(z), z, x, height(z) + 1, z, tin(x, z))
        for x in range(w):  # the walls end under it
            if z in (0, 1, d - 2, d - 1):
                b.box(x, eaves, z, x, height(z) - 1, z, "moss_x" if z in (0, d - 1) else "timber_x")
        if 2 <= z < d - 2:
            for x in (0, 1, w - 2, w - 1):
                b.box(x, eaves, z, x, height(z) - 1, z, "moss_z" if x in (0, w - 1) else "timber_z")
            for x in (16, 33):  # rafters
                b.box(x, height(z) - 2, z, x + 1, height(z) - 1, z, "timber_z")
    b.box(-4, height(middle) + 2, middle - 2, w + 3, height(middle) + 2, middle + 1, "moss_x")
    # the timber frame: posts, a beam around, braces, and trusses in the gables
    for x, z, ex, ez in ((-1, -1, 1, 1), (w, -1, -1, 1), (-1, d, 1, -1), (w, d, -1, -1)):
        for y in range(0, eaves + 1):
            for dx, dz in ((0, 0), (1, 0), (2, 0), (0, 1), (0, 2)):
                b.set(x + dx * ex, y, z + dz * ez, "timber_y")
    for x in (-1, w):
        b.box(x, eaves - 2, -1, x, eaves - 1, d, "timber_z")
        for z in range(d):  # barge boards along the slope, a king post and two struts
            b.box(x, height(z) - 2, z, x, height(z) - 1, z, "timber_z")
        b.box(x, eaves, middle - 1, x, height(middle) - 1, middle, "timber_y")
        for i in range(12):
            for z in (middle - 2 - i, middle + 1 + i):
                b.box(x, eaves + i, z, x, min(eaves + i + 1, height(z) - 1), z, "timber_z")
        for i in range(6):
            for z in (2 + i, d - 3 - i):
                b.box(x, eaves - 9 + i, z, x, eaves - 7 + i, z, "timber_z")
    for z in (-1, d):
        b.box(-1, eaves - 2, z, w, eaves - 1, z, "timber_x")
        for i in range(6):
            for x in (2 + i, w - 3 - i):
                b.box(x, eaves - 9 + i, z, x, eaves - 7 + i, z, "timber_x")
    # door and windows
    b.clear(20, 1, -1, 29, 3, -1)
    front.opening(20, 1, 10, 19, 2, frame="timber_y", lintel=2)
    b.part(door("door", 10, 19, "boards", wood="wood"), (20, 1, 0.5), (0, 1, 0))
    for u in (6, 36):
        front.window(u, 10, 8, 9, 2, trim="timber_u")
        front.box(u - 1, 9, -1, u + 8, 9, -1, "timber_x")
        for uu in (u - 1, u + 8):
            front.box(uu, 10, -1, uu, 18, -1, "timber_y")
        front.box(u - 1, 19, -1, u + 8, 19, -1, "timber_x")
    for side, u in ((left, d - 13), (right, 5)):
        side.window(u, 10, 8, 9, 2, trim="timber_u")
        for uu in (u - 1, u + 8):
            side.box(uu, 9, -1, uu, 19, -1, "timber_y")
        side.box(u, 19, -1, u + 7, 19, -1, "timber_u")
    # the canopy: planks falling to the front, on three posts with braces
    def low(z):
        return eaves - 3 - (-1 - z) // 4

    for z in range(-16, 0):
        for x in range(-3, w + 3):
            b.box(x, low(z), z, x, low(z) + 1, z, "timber_z" if x % 5 == 1 else "beam_z" if x // 5 % 3 else "wood_z")
    b.box(-1, 18, -15, w, 19, -14, "timber_x")
    for x in (-1, w // 2 - 1, w - 1):
        b.box(x, 0, -15, x + 1, low(-15) - 1, -14, "timber_y")
        b.box(x, 18, -13, x + 1, 19, -2, "timber_z")
        for i in range(5):
            for xx in (x - 1 - i, x + 2 + i):
                if -1 <= xx <= w:
                    b.box(xx, 13 + i, -15, xx, 14 + i, -14, "timber_x")
            if x != w // 2 - 1:
                b.box(x, 13 + i, -13 + i, x + 1, 14 + i, -13 + i, "timber_z")
    b.clear(18, 18, -10, 31, 19, -2)  # head room at the door
    # the sign stands on the canopy
    b.box(16, low(-6) + 2, -6, 17, 27, -5, "timber_y")
    b.box(32, low(-6) + 2, -6, 33, 27, -5, "timber_y")
    b.box(12, 26, -6, 37, 37, -6, "pine_x")
    for y in (26, 37):
        b.box(12, y, -7, 37, y, -6, "timber_x")
    for x in (12, 37):
        b.box(x, 26, -7, x, 37, -6, "timber_y")
    picture(front, 14, 28, -7, (
        "...........s..........",
        "......dddddddd.....d..",
        "....wwddsssddwwwwwdddd",
        ".wwwwwwdddddddwwww....",
        "wwwwww..w.ddd.........",
        "wwww....w.ddd.........",
        "ww........ddd.........",
    ), {"w": "gunstock", "d": "iron", "s": "zinc"})
    # workbenches: tops at y = 8 and free, vices and boxes only at their ends
    for x0 in (1, 36):
        b.box(x0, 7, -8, x0 + 12, 8, -1, "honey")
        b.box(x0, 8, -8, x0 + 12, 8, -1, "beam_x")
        for x in (x0, x0 + 11):
            for z in (-8, -3):
                b.box(x, 0, z, x + 1, 6, z + 1, "timber_y")
        b.box(x0 + 1, 2, -7, x0 + 11, 2, -2, "wood_x")
    crate(b, 4, 3, -6, 8, 5, -3, "green", "moss_x")
    b.box(9, 3, -6, 10, 3, -3, "steel")
    crate(b, 38, 3, -6, 41, 6, -3, "green", "moss_x")
    crate(b, 43, 3, -6, 46, 5, -3)
    b.box(1, 9, -4, 2, 10, -3, "iron")  # vices
    b.box(1, 9, -6, 1, 10, -5, "steel")
    b.box(48, 9, -4, 48, 11, -2, "green")
    # hammers and pliers on the wall, a lantern on a bracket
    for u in (15, 33):
        b.box(u, 16, -1, u + 2, 16, -1, "timber_x")
        b.box(u, 12, -1, u, 15, -1, "gunstock")
        b.box(u, 15, -1, u + (1 if u < 25 else 0), 15, -1, "steel")
        b.box(u + 2, 11, -1, u + 2, 15, -1, "zinc")
    b.box(3, 19, -4, 3, 19, -1, "iron")
    b.box(3, 16, -4, 3, 18, -4, "iron")
    b.box(2, 15, -5, 4, 15, -3, "iron")
    b.box(2, 12, -5, 4, 14, -3, "ember")
    b.box(2, 11, -5, 4, 11, -3, "iron")
    # the chimney stands outside at the back wall and grows out of the forge
    b.box(32, 0, d - 1, 44, 3, d + 5, "cobble")
    b.box(32, 4, d - 1, 44, 15, d + 5, "brick")
    for i in range(2):
        b.box(33 + i // 2, 16 + i * 2, d - 1, 43 - i // 2, 17 + i * 2, d + 4 - i // 2, "brick")
    b.box(34, 20, d - 2, 42, 53, d + 4, "brick")
    b.box(33, 52, d - 3, 43, 54, d + 5, "brick")
    b.box(33, 53, d - 3, 43, 53, d + 5, "brick_dark")
    b.clear(36, 46, d, 40, 54, d + 2)
    b.box(36, 45, d, 40, 45, d + 2, "ember")
    b.box(37, 47, d - 2, 39, 49, d + 4, None)
    b.box(34, 47, d, 42, 49, d + 2, None)
    b.box(36, 46, d, 40, 48, d + 2, "ember")
    # sandbags and a barrel by the left wall, a pallet at the back, a vent
    sandbags(b, -5, -2, 38, (2, 2, 2))
    b.barrel(-4, 5, r=2.9, tall=9, water=False)
    for x in (20, 23, 26):
        b.box(x, 0, d + 1, x + 1, 7, d + 1, "beam_y")
    for y in (1, 6):
        b.box(20, y, d + 2, 27, y, d + 2, "timber_x")
    b.box(8, 14, d, 18, 21, d, "timber_x")
    for y in range(15, 21):
        b.box(9, y, d, 17, y, d + (1 if y % 2 else 0), "beam_x" if y % 2 else "dark")
    # --- inside: the forge with its hood ---
    b.box(32, 1, 34, 44, 18, d - 2, "brick")
    b.box(32, 1, 34, 44, 3, d - 2, "cobble")
    b.box(35, 9, 34, 41, 15, 41, None)
    b.box(36, 9, 36, 40, 9, 40, "ember")
    b.box(37, 10, 37, 39, 10, 40, "ember")
    b.box(34, 16, 34, 42, 16, 34, "stone_trim")
    b.box(35, 8, 34, 41, 8, 41, "soot")
    b.box(36, 8, 35, 40, 8, 40, "ember")
    b.box(35, 1, 34, 41, 5, 37, None)  # logs under the hearth
    for x in (36, 38, 40):
        b.box(x, 1, 34, x, 2, 37, "log_end")
    for i in range(4):
        b.box(33 + i // 2, 19 + i * 2, 36 + i * 2, 43 - i // 2, 20 + i * 2, d - 2, "brick")
    # the anvil on its stump
    b.barrel(24, 26, y=1, r=2.9, tall=5, water=False)
    b.box(22, 1, 24, 26, 5, 28, lambda x, y, z: "bark" if b.get(x, y, z) else None)
    b.box(23, 6, 25, 25, 6, 27, "iron")
    b.box(21, 7, 25, 27, 8, 27, "zinc")
    b.box(28, 8, 26, 28, 8, 26, "zinc")
    # bellows, a trough of water
    crate(b, 32, 1, 26, 37, 4, 30, "water", "timber_x")
    # benches at the back and on the left, with boards of tools above
    b.box(4, 7, 37, 19, 8, d - 3, "honey")
    b.box(2, 7, 14, 7, 8, 31, "honey")
    for x, z in ((4, 37), (19, 37), (4, d - 3), (19, d - 3), (7, 14), (7, 31), (2, 14), (2, 31)):
        b.box(x, 1, z, x, 6, z, "timber_y")
    crate(b, 6, 1, 38, 11, 5, 42, "green", "moss_x")
    b.box(6, 9, 41, 9, 11, 43, "green")
    b.box(12, 9, 39, 16, 9, 40, "steel")
    b.box(17, 9, 42, 18, 10, 43, "red")
    b.box(4, 9, 17, 5, 9, 25, "iron")
    b.box(3, 9, 18, 3, 9, 21, "gunstock")
    b.box(5, 9, 28, 6, 10, 30, "zinc")
    b.box(5, 15, d - 4, 16, 15, d - 3, "timber_x")
    crate(b, 6, 16, d - 5, 9, 18, d - 3)
    b.box(11, 16, d - 4, 14, 17, d - 3, "zinc")
    b.box(20, 17, d - 3, 29, 17, d - 3, "timber_x")
    for x in range(21, 30, 2):
        b.box(x, 12 + x % 3, d - 3, x, 16, d - 3, "steel" if x % 4 == 1 else "iron")
    # shelves with crates on the right
    for level, y in enumerate((1, 8, 15)):
        if y > 1:
            b.box(w - 8, y - 1, 6, w - 3, y - 1, 30, "timber_z")
        for k in range(4):
            tall = 3 + (k + level) % 3
            green = (k + level) % 3 == 0
            crate(b, w - 7, y, 7 + k * 6, w - 3, y + tall, 11 + k * 6, "green" if green else "pine_x", "moss_x" if green else "beam_x")
    for z in (6, 30):
        b.box(w - 8, 1, z, w - 8, 19, z, "timber_y")
    crate(b, 33, 1, 5, 38, 5, 9, "green", "moss_x")
    b.save()


def factory():
    """The great hall where guns and tanks are made: brick below, tin above, a wide gate and a floor that has to stay
    free (x 18..58, z 6..76): things are put together there and leave through the gate."""
    w, d, eaves = 76, 90, 38
    b = Build("factory", (w, 74, d), margin=(9, 9), seed=16)
    b.reach = 48
    b.cut = eaves - 1
    front, left, right = (b.side(s) for s in ("front", "left", "right"))
    middle = w // 2

    def height(x):  # falls 1 in 3
        return eaves + min(x + 4, w + 3 - x) // 3

    def skin(x, y, z):
        inside = 0 < x < w - 1 and 0 < z < d - 1
        if y < 4:
            return "cobble"
        if y < 15:
            return "brick_dark" if (x * 7 + z * 5 + y * 3) % 23 == 0 else "brick"
        if inside:
            return "sheet_y"
        return "rust_y" if ((x + z) // 9 * 3 + y // 11 * 2) % 11 == 0 else "olive_y"

    b.box(0, 0, 0, w - 1, 0, d - 1, "stone_trim")
    b.box(0, 1, 0, w - 1, eaves + 1, d - 1, skin)
    b.clear(2, 1, 2, w - 3, eaves + 1, d - 3)
    b.box(20, 0, 4, 21, 0, d - 14, "iron")  # rails in the floor
    b.box(w - 22, 0, 4, w - 21, 0, d - 14, "iron")
    for z in range(-4, d + 4):
        for x in range(-4, w + 4):
            seam = z % 15 == 0 or x in (12, w - 13)
            b.box(x, height(x), z, x, height(x) + 1, z, "rust_x" if (x // 10 * 5 + z // 12 * 3) % 13 == 1 else "tin_dark" if x % 2 or seam else "tin_light")
        if z in (0, 1, d - 2, d - 1):
            for x in range(w):
                b.box(x, eaves, z, x, height(x) - 1, z, "olive_y")
    # a lantern along the ridge lets the light in and the smoke out
    x0, x1, base = middle - 9, middle + 8, height(middle) - 2
    for z0, z1 in ((8, d - 9),):
        for x in (x0, x1):
            b.box(x, base, z0, x, base + 9, z1, "olive_z")
            for z in range(z0 + 4, z1 - 8, 12):
                b.pane(x, base + 4, z, x, base + 8, z + 8)
        for z in (z0, z1):
            b.box(x0, base, z, x1, base + 9, z, "olive_x")
        for i in range(-2, 20):
            y = base + 10 + min(i + 2, 19 - i) // 4
            b.box(x0 + i, y, z0 - 3, x0 + i, y, z1 + 3, "tin_dark" if i % 2 else "tin_light")
        b.clear(x0 + 1, height(x0) - 1, z0 + 1, x1 - 1, base + 3, z1 - 1)
    # trusses and the rail of a crane with its hook, above everything that stands on the floor
    for z in (2, 24, 45, 66, d - 3):
        b.box(2, eaves - 2, z, w - 3, eaves - 1, z, "iron")
        for x in (20, w - 21):
            b.box(x, eaves, z, x, height(x) - 1, z, "iron")
        for x in (2, w - 3):
            b.box(x, 1, z, x, eaves - 1, z, "zinc")
    b.box(middle - 1, eaves - 4, 4, middle, eaves - 3, d - 5, "brass")
    b.box(middle - 3, eaves - 6, 78, middle + 2, eaves - 5, 82, "red")
    b.box(middle - 1, 24, 80, middle - 1, eaves - 7, 80, "steel")
    b.box(middle - 2, 22, 80, middle, 23, 80, "iron")
    # posts outside
    for z in (-1, d):
        for x in (-1, 13, w - 14, w):
            b.box(x, 0, z, x, eaves - 1, z, "timber_y")
        b.box(-1, eaves, z, w, eaves + 1, z, "timber_x")
    for x in (-1, w):
        for z in (0, 22, 45, 67, d - 1):
            b.box(x, 0, z, x, eaves - 1, z, "timber_y")
    # the gate: two leaves on each side, pushed one behind the other
    b.clear(14, 1, -1, w - 15, 34, 1)
    b.box(14, 0, -1, w - 15, 0, 1, "iron")
    b.box(-6, 35, -4, w + 5, 36, -1, "iron")
    for x0, x1 in ((-1, 13), (w - 14, w)):
        for k, z in enumerate((-2, -4)):
            shift = (-4 if x0 < 0 else 4) * k
            b.box(x0 + shift, 1, z, x1 + shift, 34, z, "moss_x" if k == 0 else "paint_x")
        a, e = x0 + (-4 if x0 < 0 else 4), x1 + (-4 if x0 < 0 else 4)
        for y in (2, 17, 33):
            b.box(a, y, -5, e, y + 1, -5, "timber_x")
        for i in range(14):
            for y in (4 + i * 13 // 14, 19 + i * 14 // 14):
                b.set(a + i, y, -5, "timber_x")
    for y in range(1, 35):  # yellow and black edges
        for x in (13, w - 14):
            b.set(x, y, -1, "brass" if y // 4 % 2 else "iron")
    # the sign on the gable
    b.box(middle - 14, eaves + 2, -2, middle + 13, eaves + 11, -1, "pine_x")
    picture(front, middle - 11, eaves + 3, -3, (
        "........iiiii.........",
        ".iiiiiiiiiiii.........",
        "........iiiiiii.......",
        "...iiiiiiiiiiiiiiiii..",
        "..iwwiiwwiiwwiiwwiiwi.",
        "...iiwwiiwwiiwwiiwwi..",
    ), {"i": "iron", "w": "steel"})
    # windows as high as a man, a row on each side
    for side in (left, right):
        for u in (6, 28, 50, 72):
            side.window(u, 17, 12, 14, 2, trim="timber_u")
    # chimneys at the back
    for x in (8, w - 19):
        b.box(x, 0, d, x + 7, 6, d + 6, "cobble")
        b.box(x + 1, 7, d, x + 6, 58, d + 5, "brick")
        b.box(x, 59, d - 1, x + 7, 61, d + 6, "brick_dark")
        b.box(x + 2, 60, d + 1, x + 5, 61, d + 4, "soot")
    # benches and stores along the back wall, tools above them
    b.box(4, 7, d - 9, 26, 8, d - 3, "honey")
    b.box(w - 27, 7, d - 9, w - 5, 8, d - 3, "honey")
    for x in (5, 25, w - 26, w - 6):
        for z in (d - 8, d - 4):
            b.box(x, 1, z, x, 6, z, "dark_y")
    b.box(8, 9, d - 7, 12, 12, d - 5, "iron")
    b.box(17, 9, d - 6, 23, 9, d - 5, "steel")
    b.box(w - 24, 9, d - 7, w - 20, 11, d - 4, "zinc")
    b.box(w - 14, 9, d - 6, w - 9, 10, d - 5, "red")
    b.box(30, 1, d - 7, 45, 10, d - 4, "rust_x")  # a stack of armour plates
    for i, x in enumerate(range(6, 26, 4)):
        b.box(x, 16 - i % 2, d - 3, x + 1, 21, d - 3, "steel" if i % 2 else "gunstock")
    # a drum and boxes outside
    b.barrel(-5, 30, r=3.2, tall=9, water=False)
    b.barrel(-5, 40, r=3.2, tall=9, water=True)
    crate(b, w + 1, 0, 26, w + 6, 5, 33, "green", "moss_x")
    crate(b, w + 1, 0, 36, w + 5, 4, 41)
    b.save()


if __name__ == "__main__":
    barracks()
    workshop()
    foreman_hut()
    storehouse()
    armoury()
    factory()
