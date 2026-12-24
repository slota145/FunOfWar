"""The village house: two rooms and a kitchen around a hall, stairs to the attic (docs/references/house.jpg)."""
from voxels import Build, door

W, D = 82, 54          # outside of the plaster
FLOOR = 6              # top of the stone base = the floor you walk on
CEILING = 31           # attic floor; from here up everything is hidden with the roof
WALL = 3


def plaster_wall(b):
    def paint(x, y, z):
        edge = min(x, W - 1 - x, z, D - 1 - z)
        if edge == 1:
            return "brick"
        return "plaster" if edge == 0 else "plaster_room"
    return paint


def shell(b):
    # base of rough stones, filled with earth
    b.box(-1, 0, -1, W, FLOOR - 2, D, "stone")
    b.box(2, 0, 2, W - 3, FLOOR - 2, D - 3, "earth")
    b.box(-1, FLOOR - 1, -1, W, FLOOR - 1, D, "stone")
    b.box(WALL, FLOOR - 1, WALL, W - WALL - 1, FLOOR - 1, D - WALL - 1, "floor_z")
    b.box(0, FLOOR, 0, W - 1, CEILING + 2, D - 1, plaster_wall(b))
    b.clear(WALL, FLOOR, WALL, W - WALL - 1, CEILING + 2, D - WALL - 1)
    # inner walls
    b.box(30, FLOOR, WALL, 31, CEILING - 1, D - 4, "plaster_room")
    b.box(48, FLOOR, WALL, 49, CEILING - 1, D - 4, "plaster_room")
    b.box(WALL, FLOOR, 28, 29, CEILING - 1, 29, "plaster_room")
    # attic floor with a hole for the stairs, on beams
    b.box(WALL, CEILING, WALL, W - 4, CEILING, D - 4, "floor_x")
    b.clear(41, CEILING, 21, 47, CEILING, 38)


def roof(b):
    height = b.gable_roof(-3, -4, W + 2, D + 3, CEILING, "x", over=4, rafter_step=9)
    for a in (0, W - WALL):
        def paint(c, y, t, a=a):
            layer = t if a == 0 else WALL - 1 - t
            return ("plaster", "brick", "plaster_room")[layer]
        b.gable_wall(height, 0, D - 1, a, WALL, CEILING + 3, paint)
    # the long walls carry the rafters up to the slope
    for z in range(WALL):
        for zz in (z, D - 1 - z):
            b.box(0, CEILING + 3, zz, W - 1, height(zz) - 1, zz, ("plaster", "brick", "beam_x")[z])
    # a ridge beam and collar beams carry the rafters
    ridge = height(D // 2)
    b.box(WALL, ridge - 3, D // 2 - 1, W - 4, ridge - 2, D // 2, "beam_x")
    # gutters and downpipes
    for z, inner in ((-5, -4), (D + 4, D + 3)):
        b.box(-3, CEILING, z, W + 2, CEILING, z, "zinc")
        pipe_z = -1 if z < 0 else D
        for i, zz in enumerate(range(z + (1 if z < 0 else -1), pipe_z + (1 if z < 0 else -1), 1 if z < 0 else -1)):
            b.set(W - 2, CEILING - 1 - i, zz, "zinc")
            b.set(W - 2, CEILING - 2 - i, zz, "zinc")
        b.box(W - 2, 1, pipe_z + (-1 if z < 0 else 1), W - 2, CEILING - 4, pipe_z + (-1 if z < 0 else 1), "zinc")


def chimney(b):
    x0, x1, z0, z1 = 50, 56, 33, 39
    # the hood of the stove narrows into the flue
    b.box(x0, FLOOR, z0 - 1, x1 + 1, FLOOR + 7, z1 + 1, "brick")
    for i in range(3):
        b.box(x0, FLOOR + 8 + i * 2, z0 - 1 + i // 2, x1 + 1 - i // 2, FLOOR + 9 + i * 2, z1 + 1 - i // 2, "plaster_light")
    b.box(x0, FLOOR + 14, z0, x1, 69, z1, "brick")
    b.box(x0 - 1, 66, z0 - 1, x1 + 1, 68, z1 + 1, "brick")
    b.box(x0 - 1, 67, z0 - 1, x1 + 1, 67, z1 + 1, "brick_dark")
    b.clear(x0 + 2, 60, z0 + 2, x1 - 2, 69, z1 - 2)
    b.box(x0 + 2, 60, z0 + 2, x1 - 2, 60, z1 - 2, "soot")
    # flashing where the chimney leaves the roof
    for z in range(z0 - 1, z1 + 2):
        y = CEILING + (D + 3 - z) + 2
        for x in (x0 - 1, x1 + 1):
            b.set(x, y, z, "stone_trim")
    b.box(x0 - 1, CEILING + D + 3 - z1 + 1, z1 + 1, x1 + 1, CEILING + D + 3 - z1 + 2, z1 + 1, "stone_trim")
    # fire door, glowing
    b.clear(x1 + 1, FLOOR + 3, z0 + 1, x1 + 1, FLOOR + 5, z1 - 1)
    b.box(x1, FLOOR + 3, z0 + 1, x1, FLOOR + 5, z1 - 1, "soot")
    b.box(x1, FLOOR + 3, z0 + 2, x1, FLOOR + 3, z1 - 2, "ember")
    # the cooking range beside it
    b.box(x0, FLOOR, z1 + 2, x1 + 1, FLOOR + 6, 49, "brick")
    b.box(x0, FLOOR + 7, z1 + 2, x1 + 1, FLOOR + 7, 49, "iron")
    b.box(x1 + 1, FLOOR + 2, z1 + 4, x1 + 1, FLOOR + 4, z1 + 7, "iron")
    for x, z in ((x0 + 2, z1 + 4), (x0 + 5, z1 + 4), (x0 + 2, z1 + 8), (x0 + 5, z1 + 8)):
        b.set(x, FLOOR + 7, z, "steel")
    b.box(x0 + 1, FLOOR + 8, z1 + 7, x0 + 3, FLOOR + 9, z1 + 9, "steel")   # a pot
    b.box(x0 + 2, FLOOR + 9, z1 + 8, x0 + 2, FLOOR + 9, z1 + 8, "red")


def outside(b):
    front, back, left, right = (b.side(s) for s in ("front", "back", "left", "right"))
    for side in (front, back, left, right):
        side.stains(46, FLOOR, CEILING - 1)
    for side in (left, right):
        side.stains(24, CEILING, CEILING + 22)
    # bare bricks, mostly in the corners as on the reference
    front.patch(3, FLOOR, 16, 9, point=1)
    front.patch(29, FLOOR, 9, 5, point=1)
    front.patch(51, FLOOR, 10, 6, point=1)
    front.patch(79, FLOOR, 15, 7, point=1)
    front.patch(29, 24, 11, 7, point=-1)
    front.patch(53, 27, 8, 4, point=-1)
    back.patch(23, FLOOR, 10, 7, point=1)
    back.patch(78, FLOOR, 15, 8, point=1)
    back.patch(54, 27, 8, 4, point=-1)
    left.patch(3, FLOOR, 14, 8, point=1)
    left.patch(51, FLOOR, 10, 6, point=1)
    right.patch(3, FLOOR, 14, 8, point=1)
    right.patch(51, FLOOR, 12, 6, point=1)
    for side in (left, right):
        side.patch(40, 36, 11, 7, "brick")
        side.patch(16, 33, 6, 4, "brick")
        side.patch(17, 43, 6, 4, "brick")
    window = dict(thickness=WALL, shutters=5)
    for u in (12, 61):
        front.window(u, 14, 8, 11, **window)
    back.window(60, 14, 8, 11, **window)
    back.window(12, 17, 5, 7, thickness=WALL, shutters=4)
    back.window(27, 17, 4, 7, thickness=WALL)
    for side in (left, right):
        side.window(9, 14, 8, 11, **window)
        side.window(35, 14, 8, 11, **window)
        side.window(24, 40, 6, 9, thickness=WALL)
    # front door with three steps, back door with a wooden lintel
    front.opening(36, FLOOR, 10, 20, WALL, "stone_trim")
    b.box(36, FLOOR - 1, 0, 45, FLOOR - 1, 2, "stone_trim")
    for i in range(2):
        b.box(33 - i, 0, -3 - i * 2, 48 + i, 3 - i * 2, -2 - i * 2, "stone_light")
    b.part(door("front_door", 10, 20, "panel"), (36, FLOOR, 1.5))
    back.opening(41, FLOOR, 9, 20, WALL, "wood_u")
    b.box(32, FLOOR - 1, D - 3, 40, FLOOR - 1, D - 1, "stone_trim")
    for i in range(2):
        b.box(30 - i, 0, D + 1 + i * 2, 42 + i, 3 - i * 2, D + 2 + i * 2, "stone_light")
    b.part(door("back_door", 9, 20, "glazed"), (32, FLOOR, D - 1.5))
    # barrel under the downpipe, firewood by the wall
    b.barrel(W + 2, 3, r=2.9, tall=9)
    for z in range(24, 36):
        for y in range(0, 6 - abs(z - 30) // 3):
            for x in (-4, -3, -2):
                b.set(x, y, z, "log_end" if (z + y * 2) % 3 and x == -4 else "bark")


def stairs(b):
    for step in range(13):
        y = FLOOR + step * 2 + 1
        z = 46 - step * 2
        b.box(41, y, z - 1, 47, y, z, "honey")
        b.box(41, y, z, 47, y, z, "wood_x")
        for x in (41, 47):
            b.box(x, y - 1, z - 2, x, y, z, "dark_y") if y - 1 > FLOOR else b.set(x, y - 1, z, "dark_y")


def inner_doors(b):
    for x0, x1, z in ((30, 31, 8), (30, 31, 35), (48, 49, 9)):
        b.clear(x0, FLOOR, z, x1, FLOOR + 19, z + 9)
        for zz in (z - 1, z + 10):
            b.box(x0, FLOOR, zz, x1, FLOOR + 20, zz, "wood_y")
        b.box(x0, FLOOR + 20, z - 1, x1, FLOOR + 20, z + 10, "wood_z")


def table(b, x0, z0, x1, z1, tall=7, wood="honey"):
    for x in (x0, x1):
        for z in (z0, z1):
            b.box(x, FLOOR, z, x, FLOOR + tall - 1, z, "wood_y")
    b.box(x0, FLOOR + tall, z0, x1, FLOOR + tall, z1, wood)


def chair(b, x, z, back):
    """4 x 4 voxels; `back` = side of the backrest."""
    b.box(x, FLOOR + 4, z, x + 3, FLOOR + 4, z + 3, "wood_x")
    for dx in (0, 3):
        for dz in (0, 3):
            b.box(x + dx, FLOOR, z + dz, x + dx, FLOOR + 3, z + dz, "dark_y")
    spots = {"left": ((0, 0), (0, 3)), "right": ((3, 0), (3, 3)), "near": ((0, 0), (3, 0)), "far": ((0, 3), (3, 3))}[back]
    for dx, dz in spots:
        b.box(x + dx, FLOOR + 5, z + dz, x + dx, FLOOR + 9, z + dz, "dark_y")
    (ax, az), (bx, bz) = spots
    b.box(x + ax, FLOOR + 8, z + az, x + bx, FLOOR + 9, z + bz, "wood_x")


def kitchen(b):
    b.box(50, FLOOR - 1, 23, W - 4, FLOOR - 1, D - 4, "floor_tile")
    # worktop along the outer wall, with a basin and bread
    b.box(72, FLOOR, 25, 78, FLOOR + 7, 32, "wood_y")
    b.box(72, FLOOR + 8, 25, 78, FLOOR + 8, 32, "honey")
    b.box(73, FLOOR, 41, 78, FLOOR + 7, 50, "wood_y")
    b.box(73, FLOOR + 8, 41, 78, FLOOR + 8, 50, "honey")
    b.box(74, FLOOR + 9, 43, 77, FLOOR + 9, 47, "steel")
    b.box(75, FLOOR + 9, 44, 76, FLOOR + 9, 46, "water")
    b.box(74, FLOOR + 9, 27, 76, FLOOR + 9, 30, "wood_z")
    b.set(75, FLOOR + 10, 28, "honey")
    b.set(75, FLOOR + 10, 29, "honey")
    # shelves with plates between the two back windows
    for y in (FLOOR + 9, FLOOR + 14):
        b.box(60, y, 48, 63, y, 50, "wood_x")
        for x in (60, 62):
            b.set(x, y + 1, 49, "china" if y > FLOOR + 10 else "blue")
            b.set(x, y + 2, 49, "china" if y > FLOOR + 10 else "blue")
    # dining table by the front window
    b.box(56, FLOOR - 1, 5, 74, FLOOR - 1, 20, "rug_edge")
    b.box(57, FLOOR - 1, 6, 73, FLOOR - 1, 19, "rug")
    table(b, 60, 9, 70, 16)
    b.box(64, FLOOR + 8, 12, 65, FLOOR + 8, 13, "china")
    b.set(62, FLOOR + 8, 11, "china")
    b.set(68, FLOOR + 8, 14, "blue")
    b.set(68, FLOOR + 9, 14, "green")
    chair(b, 55, 11, "left")
    chair(b, 72, 11, "right")
    chair(b, 63, 18, "far")


def bedroom(b):
    # bed in the back corner, its head at the back wall
    b.box(3, FLOOR, 31, 12, FLOOR + 2, 50, "wood_z")
    b.box(3, FLOOR + 3, 31, 12, FLOOR + 3, 49, "linen")
    b.box(3, FLOOR + 4, 31, 12, FLOOR + 4, 43, "blanket")
    b.box(3, FLOOR + 4, 41, 12, FLOOR + 4, 43, "linen")
    b.box(4, FLOOR + 4, 45, 11, FLOOR + 5, 48, "linen")
    b.box(3, FLOOR, 50, 12, FLOOR + 9, 50, "honey")
    b.box(3, FLOOR, 30, 12, FLOOR + 5, 30, "honey")
    # night table with a candle
    b.box(14, FLOOR, 46, 18, FLOOR + 5, 50, "wood_x")
    b.box(14, FLOOR + 3, 46, 18, FLOOR + 3, 46, "dark_x")
    b.set(16, FLOOR + 6, 48, "china")
    b.set(16, FLOOR + 7, 48, "ember")
    # wardrobe against the hall
    b.box(22, FLOOR, 46, 29, FLOOR + 18, 50, "wood_y")
    b.box(21, FLOOR + 19, 45, 29, FLOOR + 19, 50, "honey")
    b.box(25, FLOOR + 1, 46, 25, FLOOR + 17, 46, "dark_y")
    b.set(24, FLOOR + 9, 45, "steel")
    b.set(26, FLOOR + 9, 45, "steel")
    b.box(15, FLOOR - 1, 33, 26, FLOOR - 1, 42, "rug_edge")
    b.box(16, FLOOR - 1, 34, 25, FLOOR - 1, 41, "blue")


def parlour(b):
    # desk with a letter under the front window, chest and bookcase
    b.box(8, FLOOR, 3, 10, FLOOR + 6, 8, "wood_y")
    b.box(20, FLOOR, 3, 22, FLOOR + 6, 8, "wood_y")
    b.box(7, FLOOR + 7, 3, 23, FLOOR + 7, 9, "honey")
    b.box(13, FLOOR + 8, 5, 15, FLOOR + 8, 7, "linen")
    b.set(19, FLOOR + 8, 5, "iron")
    b.set(19, FLOOR + 9, 5, "ember")
    chair(b, 13, 11, "far")
    b.box(3, FLOOR, 20, 8, FLOOR + 5, 27, "wood_z")
    b.box(3, FLOOR + 4, 20, 8, FLOOR + 4, 27, "dark_z")
    for z in (21, 26):
        b.box(3, FLOOR, z, 8, FLOOR + 5, z, "iron")
    b.set(8, FLOOR + 3, 24, "steel")
    b.set(8, FLOOR + 3, 23, "steel")
    b.box(16, FLOOR, 25, 27, FLOOR + 15, 27, "wood_y")
    for row in range(3):
        y = FLOOR + 1 + row * 5
        b.clear(17, y, 25, 26, y + 3, 26)
        for x in range(17, 27):
            if b.rng.random() < 0.85:
                name = b.rng.choice(("red", "blue", "green", "honey", "linen", "dark"))
                b.box(x, y, 26, x, y + b.rng.randrange(1, 3), 26, name)
    b.box(12, FLOOR - 1, 13, 25, FLOOR - 1, 22, "rug_edge")
    b.box(13, FLOOR - 1, 14, 24, FLOOR - 1, 21, "green")


def attic(b):
    y = CEILING + 1
    b.box(8, y, 20, 17, y + 1, 36, "wood_z")          # a spare bed
    b.box(8, y + 2, 21, 17, y + 2, 32, "blanket")
    b.box(8, y + 2, 33, 17, y + 2, 36, "linen")
    b.box(66, y, 22, 72, y + 11, 27, "wood_y")        # an old wardrobe
    b.box(69, y + 1, 22, 69, y + 10, 22, "dark_y")
    b.box(62, y, 34, 68, y + 4, 38, "barn_x")         # crates
    b.box(64, y + 5, 35, 67, y + 7, 37, "wood_x")
    # a railing around the stairs
    for z in range(21, 39, 4):
        b.box(40, y, z, 40, y + 7, z, "beam_y")
    b.box(40, y + 7, 21, 40, y + 7, 38, "beam_z")


def main():
    b = Build("house", (W, 70, D), margin=(7, 6), seed=1944)
    b.cut = CEILING
    shell(b)
    roof(b)
    chimney(b)
    inner_doors(b)
    stairs(b)
    kitchen(b)
    bedroom(b)
    parlour(b)
    attic(b)
    outside(b)
    b.save()


if __name__ == "__main__":
    main()
