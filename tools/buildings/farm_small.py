"""Shed, chicken coop, well and outhouse (docs/references/farm_buildings.jpg)."""
from voxels import Build, door


def board_hut(b, w, d, base, eaves, floor):
    """Walls of upright boards on stones, with corner posts and a beam under the roof."""
    b.box(-1, 0, -1, w, base - 1, d, "stone_light")
    b.box(1, 0, 1, w - 2, base - 1, d - 2, "earth")
    b.box(1, base - 1, 1, w - 2, base - 1, d - 2, floor)
    b.box(0, base, 0, w - 1, eaves, d - 1, "barn_y")
    b.clear(1, base, 1, w - 2, eaves, d - 2)
    for side in (b.side("front"), b.side("back")):
        for u in (0, w - 2):
            side.box(u, base, -1, u + 1, eaves, -1, "dark_y")


def gables(b, height, w, d, base):
    for x in range(w):
        for z in (0, d - 1):
            for y in range(base, height(x)):
                b.set(x, y, z, "barn_y")
    for x in (0, w - 1):
        b.box(x, base, 0, x, height(x) - 1, d - 1, "barn_y")


def shed():
    w, d, base, eaves = 40, 46, 3, 27
    b = Build("shed", (w, 54, d), margin=(17, 6), seed=5)
    b.cut = eaves
    board_hut(b, w, d, base, eaves - 1, "floor_z")
    height = b.gable_roof(-4, -4, w + 3, d + 3, eaves, "z", over=5, rafter_step=10, wood="dark")
    gables(b, height, w, d, eaves)
    front = b.side("front")
    front.box(0, eaves - 1, -1, w - 1, eaves + 1, -1, "barn_u")
    middle = w // 2
    front.box(middle - 1, height(middle) - 4, -1, middle, height(middle) - 1, -1, "dark_y")
    # door, step and window
    front.box(7, base, 0, 15, base + 18, 0, None)
    front.box(5, base, -1, 6, base + 18, -1, "dark_y")
    front.box(16, base, -1, 17, base + 18, -1, "dark_y")
    front.box(4, base + 19, -1, 18, base + 20, 0, "beam_u")
    b.box(5, 0, -4, 17, 1, -2, "stone_trim")
    b.part(door("door", 9, 19, "boards"), (7, base, 0.5))
    front.window(25, base + 9, 8, 9, 1, trim="beam_u")
    front.box(24, base + 9, -1, 24, base + 17, -1, "beam_y")
    front.box(33, base + 9, -1, 33, base + 17, -1, "beam_y")
    b.side("left").window(18, base + 9, 8, 8, 1, trim="beam_u")
    # inside: workbench, shelf with cans, barrel, spade
    b.box(4, base + 7, d - 10, 24, base + 8, d - 3, "honey")
    for x in (5, 23):
        for z in (d - 9, d - 4):
            b.box(x, base, z, x, base + 6, z, "dark_y")
    b.box(9, base + 9, d - 7, 12, base + 10, d - 5, "steel")
    b.set(11, base + 11, d - 6, "steel")
    b.box(16, base + 9, d - 8, 21, base + 9, d - 5, "red")
    b.box(4, base + 15, d - 4, 26, base + 15, d - 2, "beam_x")
    for x, name in ((6, "zinc"), (9, "green"), (12, "red"), (17, "zinc"), (21, "blue")):
        b.box(x, base + 16, d - 3, x + 1, base + 18, d - 2, name)
    b.barrel(33, d - 7, y=base, r=3.2, tall=9)
    b.box(2, base, 20, 2, base + 15, 20, "beam_y")
    b.box(2, base, 18, 2, base + 4, 22, "steel")
    b.box(30, base, 14, 36, base + 4, 24, "wood_z")
    b.box(31, base + 5, 15, 35, base + 5, 22, "straw")
    # lean-to with firewood
    for i in range(16):
        b.box(w + i, 19 - i // 2, 12, w + i, 19 - i // 2, d - 1, "barn_z")
        if i % 2:
            b.box(w + i, 18 - i // 2, 12, w + i, 18 - i // 2, d - 1, "barn_z")
    for z in (14, d - 4):
        b.box(w + 12, 0, z, w + 13, 11, z + 1, "dark_y")
        b.box(w, 12, z, w + 13, 12, z, "dark_x")
    b.box(w + 13, 11, 14, w + 13, 12, d - 3, "dark_z")
    for row in range(5):
        for k in range(9 - row % 2):
            z = 17 + k * 3 + (row % 2) + (row % 2)
            if z + 1 > d - 6 - row % 2 * 3:
                continue
            if row and not (b.get(w + 5, row * 2 - 1, z) or b.get(w + 5, row * 2 - 1, z + 1)):
                continue
            for y in (row * 2, row * 2 + 1):
                b.box(w + 1, y, z, w + 10 + (k + row) % 2, y, z + 1, "bark")
                b.box(w + 11 + (k + row) % 2 - 1, y, z, w + 11 + (k + row) % 2, y, z + 1, "log_end")
    b.box(w + 9, 0, 6, w + 11, 1, 11, "bark")
    b.save()


def chicken_coop():
    w, d, legs, eaves = 21, 24, 8, 23
    b = Build("chicken_coop", (w, 40, d), margin=19, seed=9)
    b.cut = eaves
    for x in (0, w - 2):
        for z in (0, d - 2):
            b.box(x, 0, z, x + 1, legs, z + 1, "dark_y")
            for i in range(1, 5):
                xx = x + 1 + i if x == 0 else x - i
                b.box(xx, legs - 6 + i, z, xx, legs - 5 + i, z, "dark_y")
    b.box(-1, legs, -1, w, legs, d, "dark_x")
    b.box(0, legs + 1, 0, w - 1, eaves, d - 1, "barn_y")
    b.clear(1, legs + 1, 1, w - 2, eaves, d - 2)
    height = b.gable_roof(-3, -3, w + 2, d + 2, eaves, "z", over=4, rafter_step=8, wood="dark")
    gables(b, height, w, d, eaves)
    front = b.side("front")
    front.box(w // 2, height(w // 2) - 3, -1, w // 2, height(w // 2) - 1, -1, "dark_y")
    # hatch, its little door and the ramp
    front.box(7, legs + 1, 0, 13, legs + 9, 0, None)
    front.box(6, legs + 10, -1, 14, legs + 10, 0, "beam_u")
    for i in range(6):
        for y in range(9):
            b.set(6, legs + 1 + y, -1 - i, "brace" if y in (1, 7) else "beam_y")
    for i in range(16):
        y = legs - i // 2
        b.box(7, y, -1 - i, 13, y, -1 - i, "beam_x" if i % 4 else "brace")
        if i % 2 and y > 0:
            b.box(7, y - 1, -1 - i, 13, y - 1, -1 - i, "beam_x")
    front.window(8, legs + 13, 5, 5, 1, trim="beam_u")
    for x in range(1, w - 1):
        for z in range(1, d - 1):
            if b.rng.random() < 0.5:
                b.set(x, legs + 1, z, "straw")
    for x in range(8, 13):
        b.set(x, legs + 1, -1, "straw")
    b.box(1, legs + 8, 15, w - 2, legs + 8, 15, "beam_x")   # a perch with two hens
    for x in (6, 12):
        b.box(x, legs + 9, 14, x + 2, legs + 11, 16, "linen")
        b.set(x + 1, legs + 12, 14, "linen")
        b.set(x + 1, legs + 13, 14, "red")
        b.set(x + 1, legs + 12, 13, "straw")
    # nesting boxes under a small tiled roof
    b.box(w, legs + 1, 4, w + 6, legs + 7, 21, "barn_x")
    for z in (5, 11, 17):
        b.clear(w + 2, legs + 3, z, w + 6, legs + 6, z + 3)
        b.box(w + 2, legs + 3, z, w + 5, legs + 3, z + 3, "straw")
        b.set(w + 4, legs + 4, z + 1, "china")
    for i in range(9):
        y = legs + 12 - i // 2
        b.box(w + i, y, 2, w + i, y, 23, "tile_z")
        if i % 2:
            b.box(w + i, y - 1, 2, w + i, y - 1, 23, "tile_z")
    for z in (4, 21):
        b.box(w, legs + 8, z, w + 6, legs + 8, z, "barn_x")
        b.box(w, legs + 9, z, w + 3, legs + 10, z, "barn_x")
    # the run: a frame with wire net
    x0, x1, z0, z1, top = -16, -1, 3, 22, 17
    for x in (x0, x1):
        for z in (z0, z1):
            b.box(x, 0, z, x, top, z, "beam_y")
    for y in (0, top):
        b.box(x0, y, z0, x1, y, z0, "beam_x")
        b.box(x0, y, z1, x1, y, z1, "beam_x")
        b.box(x0, y, z0, x0, y, z1, "beam_z")
        b.box(x1, y, z0, x1, y, z1, "beam_z")
    b.box(x0 + 8, 1, z0, x0 + 8, top - 1, z0, "beam_y")
    b.box(x0 + 1, 9, z0, x0 + 7, 9, z0, "beam_x")
    b.pane(x0 + 1, 1, z0, x0 + 7, 8, z0, 1)
    b.pane(x0 + 1, 10, z0, x0 + 7, top - 1, z0, 1)
    b.pane(x0 + 9, 1, z0, x1 - 1, top - 1, z0, 1)
    b.pane(x0 + 1, 1, z1, x1 - 1, top - 1, z1, 1)
    b.pane(x0, 1, z0 + 1, x0, top - 1, z1 - 1, 1)
    b.pane(x0 + 1, top, z0 + 1, x1 - 1, top, z1 - 1, 1)
    b.box(x0 + 1, 0, z0 + 1, x1 - 1, 0, z1 - 1, lambda x, y, z: "straw" if b.rng.random() < 0.3 else "earth")
    b.box(-10, 1, 12, -8, 3, 15, "linen")   # one more hen, pecking
    b.set(-9, 3, 11, "red")
    b.box(-9, 1, 11, -9, 2, 11, "linen")
    b.save()


def well():
    n = 21
    b = Build("well", (n, 38, n), margin=8, seed=2)
    b.reach = 40
    c = n / 2
    for y in range(11):
        for z in range(n):
            for x in range(n):
                far = ((x + 0.5 - c) ** 2 + (z + 0.5 - c) ** 2) ** 0.5
                outer = 10.6 if y < 2 or y > 8 else 9.8
                if 6.4 < far < outer:
                    b.set(x, y, z, "stone_light" if y > 8 else "stone")
                elif far <= 6.4 and y == 0:
                    b.set(x, y, z, "water")
    for x in (1, n - 3):
        b.box(x, 9, 9, x + 1, 24, 11, "dark_y")
        for i in range(1, 5):
            for z in (9 - i, 11 + i):
                b.box(x, 18 + i, z, x, 19 + i, z, "dark_y")
    height = b.gable_roof(-3, -1, n + 2, n, 23, "x", rafter_step=0)
    for x in (1, n - 2):
        for z in range(2, n - 2):
            b.set(x, height(z) - 1, z, "dark_z")
        b.box(x, 24, 3, x, 24, n - 4, "dark_z")
        b.box(x, 24, 10, x, height(10) - 1, 10, "dark_y")
    for z in (3, n - 4):
        b.box(1, height(z) - 1, z, n - 2, height(z) - 1, z, "dark_x")
    # windlass with rope, crank and bucket
    b.box(3, 17, 9, n - 4, 19, 11, "dark_x")
    b.box(8, 16, 8, 12, 20, 12, lambda x, y, z: None if y in (16, 20) and z in (8, 12) else "rope")
    b.box(10, 8, 8, 10, 16, 8, "rope")
    b.box(n - 1, 18, 10, n + 2, 18, 10, "steel")
    b.box(n + 2, 14, 10, n + 2, 18, 10, "beam_y")
    b.box(n + 2, 14, 10, n + 5, 14, 10, "beam_x")
    for y in range(11, 16):
        for z in range(2, 7):
            for x in range(13, 18):
                far = ((x - 15) ** 2 + (z - 4) ** 2) ** 0.5
                if far < 2.4 and not (y > 12 and far < 1.5):
                    b.set(x, y, z, "zinc" if y in (12, 15) else "wood_y")
    for x in (13, 17):
        b.box(x, 16, 4, x, 17, 4, "steel")
    b.box(13, 18, 4, 17, 18, 4, "steel")
    b.save()


def outhouse():
    w, d, base = 14, 14, 2
    b = Build("outhouse", (w, 32, d), margin=5, seed=4)
    b.cut = 25
    b.box(-1, 0, -1, w, base - 1, d, "stone_light")
    b.box(1, base - 1, 1, w - 2, base - 1, d - 2, "floor_x")
    b.box(2, 0, -4, w - 3, 0, -2, "stone_trim")
    b.box(0, base, 0, w - 1, 27, d - 1, "barn_y")
    b.clear(1, base, 1, w - 2, 27, d - 2)
    # the roof falls to the back
    for z in range(-3, d + 3):
        y = 28 - (z + 3) // 5
        b.box(-2, y, z, w + 1, y, z, "barn_z")
        if (z + 3) % 5 == 0 and z > -3:
            b.box(-2, y + 1, z, w + 1, y + 1, z, "barn_z")
        if 0 <= z < d:
            b.clear(0, y + 1, z, w - 1, 28, z)
            if (z + 3) % 5 == 0:
                b.box(0, y + 1, z, w - 1, y + 1, z, "barn_z")
    front = b.side("front")
    front.box(2, base, 0, 11, base + 19, 0, None)
    for u in (0, 1, 12, 13):
        front.box(u, base, -1, u, 26, -1, "dark_y")
    front.box(1, base + 20, -1, 12, base + 21, -1, "beam_u")
    b.part(door("door", 10, 20, "boards", heart=True), (2, base, 0.5))
    # the bench
    b.box(1, base, 7, w - 2, base + 4, d - 2, "honey")
    b.box(5, base + 4, 8, 8, base + 4, 11, "dark")
    b.box(6, base + 5, 8, 7, base + 5, 11, None)
    b.box(1, base + 9, 9, 1, base + 11, 10, "linen")      # the newspaper
    b.box(11, 15, d - 1, 11, 16, d - 1, None)
    b.box(w - 1, 18, 9, w - 1, 19, 9, None)
    b.save()


def main():
    shed()
    chicken_coop()
    well()
    outhouse()


if __name__ == "__main__":
    main()
