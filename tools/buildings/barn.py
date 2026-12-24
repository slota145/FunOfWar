"""The barn: hay inside, a loft, open gates and two lean-to roofs (docs/references/farm_buildings.jpg)."""
from voxels import Build

LEFT, MAIN, RIGHT, D = 14, 72, 25, 84
W = LEFT + MAIN + RIGHT
X0, X1 = LEFT, LEFT + MAIN - 1
EAVES = 36


def lean_to(b, x_wall, x_end, z0, z1, high, tiles):
    """A roof falling 1 in 2 from the wall to a row of posts. `tiles` rows next to the wall are tiled."""
    way = 1 if x_end > x_wall else -1
    length = abs(x_end - x_wall)
    for i in range(length + 1):
        x, y = x_wall + way * i, high - i // 2
        name = "tile_z" if i < tiles else "barn_z"
        b.box(x, y, z0 - 2, x, y, z1 + 2, name)
        if i % 2 and i < length:
            b.box(x, y - 1, z0 - 2, x, y - 1, z1 + 2, name)
    post = x_end - way * 3
    top = high - (length - 3) // 2 - 1
    b.box(post, top - 1, z0, post, top, z1, "dark_z")
    count = 3 if z1 - z0 > 40 else 2
    for k in range(count):
        z = z0 + round(k * (z1 - z0 - 1) / (count - 1))
        b.box(min(post, post + way), 0, z, max(post, post + way), top - 1, z + 1, "dark_y")
        for i in range(1, 6):  # braces
            for zz in (z - i, z + 1 + i):
                if z0 <= zz <= z1:
                    b.box(post, top - 8 + i, zz, post, top - 7 + i, zz, "dark_y")
        for x in range(x_wall + way, post, way):  # tie beam to the wall
            b.set(x, top - 1, z, "dark_x")


def main():
    b = Build("barn", (W, 78, D), margin=4, seed=7)
    b.cut = EAVES
    b.reach = 36
    # stone footing, earth floor
    b.box(X0, 0, 0, X1, 3, D - 1, "stone_light")
    b.box(X0 + 1, 0, 1, X1 - 1, 3, D - 2, None)
    b.box(X0 + 1, 0, 1, X1 - 1, 0, D - 2, "earth")
    # board walls on a frame of beams
    for x in (X0, X1):
        b.box(x, 4, 0, x, EAVES + 3, D - 1, "barn_y")
    for z in (0, D - 1):
        b.box(X0, 4, z, X1, EAVES + 3, z, "barn_y")
    for z in (1, 27, 55, D - 3):
        for x in (X0 + 1, X1 - 2):
            b.box(x, 1, z, x + 1, EAVES + 2, z + 1, "dark_y")
        b.box(X0 + 1, EAVES - 2, z, X1 - 1, EAVES - 1, z + 1, "dark_x")
    for x in (X0 + 1, X1 - 1):
        b.box(x, 18, 1, x, 19, D - 2, "dark_z")
        b.box(x, EAVES - 1, 1, x, EAVES + 1, D - 2, "dark_z")
    height = b.gable_roof(X0 - 4, -3, X1 + 4, D + 2, EAVES, "z", over=5, rafter_step=12, wood="dark")
    for x in (X0, X0 + 1, X1 - 1, X1):
        b.box(x, EAVES + 2, 0, x, height(x) - 1, D - 1, "dark_z")
    for z in (0, D - 1):
        for x in range(X0, X1 + 1):
            for y in range(EAVES, height(x)):
                b.set(x, y, z, "barn_y")
    ridge = height(X0 + MAIN // 2)
    b.box(X0 + MAIN // 2 - 1, ridge - 3, 1, X0 + MAIN // 2, ridge - 2, D - 2, "dark_z")
    # beams across the gables, corner boards
    for z in (-1, D):
        b.box(X0, EAVES - 1, z, X1, EAVES + 1, z, "beam_x")
        for x in (X0, X1 - 1):
            b.box(x, 4, z, x + 1, EAVES - 2, z, "dark_y")
        middle = X0 + MAIN // 2
        b.box(middle - 1, ridge - 6, z, middle, ridge - 1, z, "dark_y")
    front = b.side("front")
    # the big gate, 3 m wide, leaves open
    g0, g1 = X0 + 21, X0 + 50
    b.clear(g0, 1, 0, g1, 28, 0)
    b.box(g0, 0, 0, g1, 0, 1, "earth")
    front.box(g0 - 3, 29, -1, g1 + 3, 31, 0, "barn_u")
    b.box(g0 - 3, 29, -2, g1 + 3, 29, -2, "dark_x")
    for u in (g0 - 3, g1 + 1):
        front.box(u, 0, -1, u + 2, 28, 0, "dark_y")
    for u0, way in ((g0 - 3, -1), (g1 + 3, 1)):
        for i in range(14):
            for y in range(1, 28):
                batten = y in (3, 4, 14, 15, 24, 25)
                k = (y - 5) % 10 if y > 4 else 0
                brace = not batten and 5 <= y <= 23 and abs(k * 1.5 - i) < 1.2
                b.set(u0 + way * i, y, -2, "brace" if batten or brace else "beam_y")
                if batten and i < 3:
                    b.set(u0 + way * i, y, -3, "iron")
    # loft door with its own two leaves
    l0, l1, low, top = X0 + 29, X0 + 42, EAVES + 3, EAVES + 17
    b.clear(l0, low, 0, l1, top, 0)
    front.box(l0 - 2, top + 1, -1, l1 + 2, top + 2, 0, "barn_u")
    for u0, way in ((l0 - 1, -1), (l1 + 1, 1)):
        front.box(u0, low, -1, u0, top, -1, "dark_y")
        for i in range(7):
            for y in range(low, top + 1):
                batten = y in (low + 1, low + 2, top - 2, top - 1)
                k = (y - low - 3) * 7 / 9
                brace = low + 2 < y < top - 2 and abs(k - i) < 1
                b.set(u0 + way * i, y, -2, "brace" if batten or brace else "beam_y")
    # back door for people
    back = b.side("back")
    back.box(W - 1 - X0 - 40, 1, 0, W - 1 - X0 - 31, 21, 0, None)
    back.box(W - 1 - X0 - 42, 22, -1, W - 1 - X0 - 29, 23, 0, "barn_u")
    # hay loft: a floor over the back half and a strip at the front, with a ladder
    b.box(X0 + 1, EAVES, 28, X1 - 1, EAVES, D - 2, "floor_x")
    b.box(X0 + 1, EAVES, 1, X1 - 1, EAVES, 12, "floor_x")
    b.box(X0 + 1, EAVES - 1, 27, X1 - 1, EAVES, 28, "dark_x")
    for z in (27, 55):  # posts under the loft
        for x in (X0 + 19, X0 + 51):
            b.box(x, 1, z, x + 1, EAVES - 1, z + 1, "dark_y")
    for y in range(1, EAVES + 6):
        for x in (X0 + 56, X0 + 62):
            b.set(x, y, 26, "beam_y")
        if y % 3 == 0:
            b.box(X0 + 57, y, 26, X0 + 61, y, 26, "beam_x")
    for x, y, z, turn in ((23, 1, 13, False), (33, 1, 14, False), (23, 1, 20, False), (33, 1, 21, False), (26, 6, 16, False), (8, 1, 40, False), (8, 1, 48, False),
                          (54, 1, 60, True), (54, 1, 70, True), (61, 1, 60, True), (61, 1, 70, True), (57, 6, 64, True),
                          (6, 1, 66, False), (17, 1, 68, True),
                          (30, EAVES + 1, 3, False), (30, EAVES + 1, 40, False), (41, EAVES + 1, 40, False),
                          (30, EAVES + 1, 48, False), (36, EAVES + 6, 43, True), (20, EAVES + 1, 60, True), (45, EAVES + 1, 64, False)):
        b.bale(X0 + x, y, z, 9, 6, 5, turn)
    # loose hay by the gates and on the floor
    for _ in range(330):
        x, z = int(b.rng.gauss((g0 + g1) / 2, 9)), int(abs(b.rng.gauss(0, 13))) - 4
        if X0 + 3 < x < X1 - 3 and -4 < z < D - 4 and not b.get(x, 1 if z > 0 else 0, z):
            b.set(x, 1 if z > 0 else 0, z, "straw")
    for x in range(l0 + 1, l1):
        for y in range(b.rng.randrange(0, 5)):
            b.set(x, low - 1 - y, -2, "straw")
        b.set(x, low, -1, "straw")
        b.set(x, low - 1, -1, "straw")
    # tools on the wall: a fork and a rake
    b.box(X1 - 1, 6, 38, X1 - 1, 22, 38, "beam_y")
    b.box(X1 - 1, 22, 36, X1 - 1, 26, 40, lambda x, y, z: "steel" if z % 2 == 0 or y == 22 else None)
    # lean-tos, right with bales, left with a barrel
    lean_to(b, X1 + 1, W + 2, 6, D - 10, 30, 9)
    lean_to(b, X0 - 1, -2, 8, D - 30, 28, 0)
    b.bale(X1 + 6, 0, 10, 9, 7, 6)
    b.bale(X1 + 5, 0, 44, 9, 7, 6)
    b.bale(X1 + 5, 0, 52, 9, 7, 6)
    b.bale(X1 + 6, 7, 48, 9, 7, 6)
    b.barrel(6, 18, r=3.2, tall=9, water=False)
    b.save()


if __name__ == "__main__":
    main()
