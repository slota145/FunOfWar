"""Buildings of the beach: the small and the large bunker (docs/references/bunkers.jpg), the lighthouse and the wooden
stairs up the cliff (docs/references/beach_view.jpg).

The door of a bunker is in its front, like in every building of the base; it shoots out of its back wall.
Bunkers have no floor of their own, so that a gun can be rolled in.
"""
import math

from voxels import Build


def concrete(b):
    """Boards of the formwork left their lines; here and there it is stained and mossy."""
    def name(x, y, z):
        k = b.rng.random()
        if (x // 9 * 7 + y // 6 * 5 + z // 9 * 3) % 11 == 0 and k < 0.75:
            return "concrete_dark"
        if y % 7 == 6 and k < 0.55:
            return "concrete_dark"
        return "concrete_light" if k < 0.05 else "concrete"
    return name


def moss(b, x0, x1, z0, z1, y, count):
    """Moss and tufts of grass on the roof, creeping over its edges."""
    rng = b.rng
    for _ in range(count):
        cx, cz, r = rng.uniform(x0, x1), rng.uniform(z0, z1), rng.uniform(3, 6.5)
        for x in range(int(cx - r), int(cx + r) + 1):
            for z in range(int(cz - r), int(cz + r) + 1):
                if x0 <= x <= x1 and z0 <= z <= z1 and math.hypot(x - cx, z - cz) < r * rng.uniform(0.75, 1.05) and b.get(x, y, z):
                    b.set(x, y, z, "moss")
                    if rng.random() < 0.10:
                        for k in range(rng.randrange(1, 4)):
                            b.set(x, y + 1 + k, z, "grass_y")
    for _ in range(count * 3):  # runs down the walls
        side = rng.randrange(4)
        x, z = [(rng.randrange(x0, x1), z0), (rng.randrange(x0, x1), z1), (x0, rng.randrange(z0, z1)), (x1, rng.randrange(z0, z1))][side]
        for w in range(rng.randrange(1, 4)):
            for k in range(rng.randrange(1, 7)):
                xx, zz = (x + w, z) if side < 2 else (x, z + w)
                if xx <= x1 and zz <= z1 and b.get(xx, y - k, zz):
                    b.set(xx, y - k, zz, "moss")


def shell(b, w, d, tall, wall, roof):
    """Walls and a thick roof with cut edges."""
    face = concrete(b)
    b.box(0, 0, 0, w - 1, tall - 1, d - 1, face)
    b.clear(wall, 0, wall, w - 1 - wall, tall - 1 - roof, d - 1 - wall)
    for k in range(3):  # the roof steps in at the top
        y = tall - 1 - k
        for t in range(3 - k):
            for x in range(w):
                b.set(x, y, t, None)
                b.set(x, y, d - 1 - t, None)
            for z in range(d):
                b.set(t, y, z, None)
                b.set(w - 1 - t, y, z, None)
    for x in (0, w - 1):  # and the corners are blunt
        for z in (0, d - 1):
            for y in range(tall):
                b.set(x, y, z, None)
    for x, dx in ((3, 1), (w - 4, -1)):
        for z in range(3, d - 3):
            b.box(x if dx > 0 else x, 0, z, x, 1, z, "concrete_dark") if b.get(x, 0, z) else None
    return face


def buttress(b, x0, x1, high, face, long, back):
    """A sloping wing beside the door (or the slit)."""
    for i in range(long):
        z = -1 - i if not back else b.d + i
        b.box(x0, 0, z, x1, max(1, high - round(i * high / long)), z, face)


def bunker():
    w, d, tall, wall = 42, 38, 25, 5
    b = Build("bunker", (w, tall + 5, d), margin=9, seed=21)
    b.reach = 40
    b.cut = tall - 6
    face = shell(b, w, d, tall, wall, 5)
    # the door with a step and two wings
    b.clear(16, 0, 0, 25, 17, wall - 1)
    b.box(14, 18, -1, 27, 20, 0, face)
    buttress(b, 12, 14, 16, face, 8, False)
    buttress(b, 27, 29, 16, face, 8, False)
    # the slit: wide outside, narrow inside, and going on around the corners
    b.clear(5, 9, d - wall, w - 6, 17, d - 1)
    b.box(3, 18, d, w - 4, 19, d + 1, face)
    b.box(3, 7, d, w - 4, 8, d, face)
    b.box(8, 0, d, w - 9, 5, d + 3, face)
    b.box(10, 6, d, w - 11, 6, d + 2, face)
    for x0, x1 in ((0, wall - 1), (w - wall, w - 1)):
        b.clear(x0, 10, d - 15, x1, 16, d - 8)
    # inside: a shelf, a bench with bags, a lamp
    b.box(wall, 12, 10, wall + 2, 12, 22, "beam_z")
    b.box(wall, 13, 12, wall + 1, 15, 14, "brass")
    b.box(wall, 13, 17, wall + 2, 15, 20, "tin_dark")
    b.box(w - wall - 5, 3, 7, w - wall - 1, 4, 17, "burlap")
    b.box(w - wall - 5, 0, 7, w - wall - 1, 2, 17, "burlap_dark")
    b.box(20, tall - 7, 18, 21, tall - 6, 19, "ember")
    b.box(-2, 14, 8, -1, 19, 9, "iron")
    moss(b, 3, w - 4, 3, d - 4, tall - 1, 6)
    b.save()


def gun_bunker():
    w, d, tall, wall = 60, 60, 29, 6
    b = Build("gun_bunker", (w, tall + 5, d), margin=11, seed=22)
    b.reach = 48
    b.cut = tall - 7
    face = shell(b, w, d, tall, wall, 6)
    # double doors in the front, wide enough for a gun, and always open
    b.clear(16, 0, 0, 43, 21, wall - 1)
    b.box(13, 22, -1, 46, 24, 0, face)
    buttress(b, 10, 12, 18, face, 9, False)
    buttress(b, 47, 49, 18, face, 9, False)
    for x in (14, 45):
        b.box(x, 0, -10, x, 19, -1, "sheet_y")
        for y in (3, 15):
            b.box(x, y, -10, x, y + 1, -1, "rust_y")
    # the embrasure with stepped cheeks and bags before it
    for k in range(wall):
        t = wall - 1 - k
        b.clear(12 - k, 5, d - 1 - t, w - 13 + k, 17 + k // 2, d - 1 - t)
    b.box(6, 21, d, w - 7, 23, d + 1, face)
    for i in range(9):
        x = 8 + i * 5
        out = d + 2 + round(3.5 * (1 - ((i - 4) / 4.4) ** 2))
        for row in range(2):
            b.box(x + row, row * 2, out, x + 3 + row, row * 2 + 1, out + 3, "burlap" if (i + row) % 3 else "burlap_dark")
    for x0, x1 in ((-5, -1), (w, w + 4)):
        b.box(x0, 0, 34, x1, 15, 50, face)
    for x in (0, w - 1):  # louvres
        b.box(x, 15, 20, x, 21, 27, "rust_y")
        for y in range(15, 22, 2):
            b.box(x, y, 21, x, y, 26, "zinc")
    # shelves with shells along the walls
    for x0, x1, out in ((wall, wall + 3, 1), (w - wall - 4, w - wall - 1, -1)):
        for y in (3, 9, 15):
            b.box(x0, y, 10, x1, y, 26, "concrete_light")
            for z in range(11, 26, 3):
                b.box(x0 + 1, y + 1, z, x0 + 2, y + 3, z, "brass")
    b.box(29, tall - 8, 28, 31, tall - 7, 30, "ember")
    moss(b, 3, w - 4, 3, d - 4, tall - 1, 10)
    b.save()


def lighthouse():
    r, tower = 17, 88
    size = 2 * r + 1
    c = r + 0.5
    b = Build("lighthouse", (size, tower + 28, size), margin=7, seed=23)
    b.reach = 30
    b.cut = 30

    def disc(y, radius, name, inner=-1.0):
        for z in range(-5, size + 5):
            for x in range(-5, size + 5):
                far = math.hypot(x + 0.5 - c, z + 0.5 - c)
                if inner < far <= radius:
                    b.set(x, y, z, name(x, y, z) if callable(name) else name)

    def wall_name(x, y, z):
        return "plaster_stain" if b.rng.random() < 0.05 else "plaster_light"

    for y in range(tower):
        if y < 12:
            disc(y, r + 2.4 - y * 0.05, "stone" if y < 10 else "stone_light", r - 5)
        else:
            radius = r - 2.5 - 6.0 * (y - 12) / (tower - 12)
            band = 34 <= y < 48 or 66 <= y < 78
            disc(y, radius, "red_wall" if band else wall_name, radius - 3.2)
        if y == 0:
            disc(y, r - 4, "floor_tile")
        elif y in (30, 58, tower - 1):
            disc(y, r - 4 if y < 40 else r - 8, "floor_x")
    # the gallery, the lamp and its hat
    for k in range(3):
        disc(tower + k, 11.5 + k * 1.2, "stone_trim")
    for y in range(tower + 3, tower + 10):
        for i in range(16):
            a = math.tau * i / 16
            b.set(int(c + 13 * math.cos(a)), y, int(c + 13 * math.sin(a)), "iron")
    disc(tower + 9, 13.6, "iron", 12.2)
    disc(tower + 3, 8.5, "red_wall")
    for y in range(tower + 4, tower + 16):
        for i in range(8):
            a = math.tau * (i + 0.5) / 8
            b.box(int(c + 7.2 * math.cos(a)), y, int(c + 7.2 * math.sin(a)), int(c + 7.2 * math.cos(a)), y, int(c + 7.2 * math.sin(a)), "iron")
        disc(y, 3.2, "ember" if tower + 6 < y < tower + 13 else "zinc")
    for k in range(9):
        disc(tower + 16 + k, 9.8 - k * 1.1, "tile_x")
    b.box(int(c), tower + 25, int(c), int(c), tower + 26, int(c), "iron")
    # door and windows
    d0 = int(c) - 4
    b.clear(d0, 1, -3, d0 + 8, 20, 9)
    b.box(d0 - 2, 21, -2, d0 + 10, 23, 5, "stone_trim")
    b.box(d0 - 2, 0, -6, d0 + 10, 0, -2, "stone_trim")
    for y in (38, 64):
        b.clear(int(c) - 2, y, 0, int(c) + 2, y + 7, 12)
        b.clear(int(c) - 2, y, size - 13, int(c) + 2, y + 7, size - 1)
    b.save()


def cliff_stairs():
    """Up from the front: 3.5 m on 5.5 m of ground. The ground below it slopes, too."""
    w, d, high = 24, 56, 35
    b = Build("cliff_stairs", (w, high + 14, d), margin=3, seed=24)
    b.reach = 60
    steps = 28  # low ones: soldiers look half a metre ahead
    for i in range(steps):
        z, y = 2 * i, round((i + 1) * high / steps)
        b.box(0, y - 1, z, w - 1, y - 1, z + 2 if i < steps - 1 else d - 1, "beam_x" if i % 3 else "wood_x")
        for x in (1, w - 3):
            b.box(x, max(0, y - 6), z, x + 1, y - 2, z + 1, "dark_z")
    for x in (0, w - 2):
        for i in (0, 8, 16, 26):
            z, y = 2 * i + 1, round((i + 1) * high / steps)
            b.box(x, 0, z, x + 1, y + 11, z + 1, "dark_y")
        for z in range(1, d - 2):
            y = round((z / 2 + 0.6) * high / steps) + 10
            b.box(x, y, z, x + 1, y + 1, z, "beam_z")
            b.box(x, y - 5, z, x, y - 5, z, "beam_z")
    b.save()


if __name__ == "__main__":
    bunker()
    gun_bunker()
    lighthouse()
    cliff_stairs()
