"""The windmill: an eight-sided stone tower with a wooden cap; the sails are a separate, turning part."""
from voxels import Build, door

R = 31                       # half of the width at the ground
C = R + 0.5                  # middle of the tower in cells
TOWER, TOP = 74, 102
FLOOR_1, FLOOR_2 = 28, 53


def ring(x, z):
    """Distance from the middle measured like an octagon."""
    dx, dz = abs(x + 0.5 - C), abs(z + 0.5 - C)
    return max(dx, dz, (dx + dz) * 0.7071)


def radius(y):
    if y < 10:
        return R + 0.6
    return R - 1.5 - 8.0 * (y - 10) / (TOWER - 10)


def sails():
    size = 124
    b = Build("sails", (size, size, 4), margin=1, seed=3)
    mid = size // 2

    def arm(i, j, d, name):
        """i along the arm, j across it, for all four arms."""
        for turn in range(4):
            x, y = i, j
            for _ in range(turn):
                x, y = -y - 1, x
            along = name if not name.endswith("_i") else name[:-1] + ("x" if turn % 2 == 0 else "y")
            b.set(mid + x, mid + y, d, along)

    for i in range(0, mid):
        for j in (-1, 0):
            arm(i, j, 2, "dark_i" if i < 14 else "beam_i")
    for i in range(14, mid):
        for j in range(1, 13):
            if i in (14, mid - 1) or j in (4, 8, 12) or (i - 14) % 4 == 0:
                arm(i, j, 1, "beam_i")
    b.box(mid - 3, mid - 3, 1, mid + 2, mid + 2, 3, "iron")
    b.box(mid - 2, mid - 2, 0, mid + 1, mid + 1, 0, "zinc")
    b.origin = (mid, mid, 4)
    return b


def main():
    size = 2 * R + 1
    b = Build("windmill", (size, 104, size), margin=6, seed=11)
    b.cut = FLOOR_1
    b.reach = 36
    for y in range(TOWER):
        r = radius(y)
        for z in range(size):
            for x in range(size):
                far = ring(x, z)
                if far > r:
                    continue
                if far > r - 3.2:
                    b.set(x, y, z, "stone_light" if y < 10 and y >= 8 and far > R - 1.6 else "stone")
                elif y == 0:
                    b.set(x, y, z, "earth")
                elif y == 1:
                    b.set(x, y, z, "floor_x")
                elif y in (FLOOR_1, FLOOR_2):
                    b.set(x, y, z, "floor_x")
                elif y in (FLOOR_1 - 1, FLOOR_1 - 2, FLOOR_2 - 1) and (x - 4) % 13 < 2:
                    b.set(x, y, z, "dark_z")
    low = int(C - R)
    # door with stone jambs; the wall is 4 deep there
    d0 = int(C) - 4
    b.clear(d0, 2, low, d0 + 8, 20, low + 5)
    b.box(d0, 1, low - 1, d0 + 8, 1, low + 4, "stone_trim")
    b.box(d0 - 3, 0, low - 4, d0 + 11, 0, low - 1, "stone_trim")
    for x in (d0 - 2, d0 - 1, d0 + 9, d0 + 10):
        b.box(x, 2, low - 1, x, 20, low, "stone_trim")
    for i, y in enumerate(range(21, 24)):
        b.box(d0 - 2 + i, y, low - 1, d0 + 10 - i, y, low + 2, "stone_trim")
    b.part(door("door", 9, 19, "boards"), (d0, 2, low + 1.5))
    # windows
    for y, u in ((36, int(C) - 3), (58, int(C) - 2)):
        for face in range(4):
            wide, tall = (7, 9) if y == 36 else (5, 7)
            edge = int(C - radius(y)) + 1
            far = size - 1 - edge
            if (face + (y == 58)) % 2 and face != 0:
                continue
            for i in range(-2, wide + 2):
                for v in range(-2, tall + 2):
                    frame = i < 0 or v < 0 or i >= wide or v >= tall
                    for d in range(-1, 6):
                        x, z = {0: (u + i, edge + d), 1: (far - d, u + i), 2: (u + i, far - d), 3: (edge + d, u + i)}[face]
                        if not frame:
                            b.set(x, y + v, z, None)
                        elif -1 <= i <= wide and -1 <= v <= tall and d in (-1, 0, 1):
                            b.set(x, y + v, z, "beam_x" if v in (-1, tall) else "beam_y")
            ends = {0: (u, edge + 1, u + wide - 1, edge + 1), 1: (far - 1, u, far - 1, u + wide - 1),
                    2: (u, far - 1, u + wide - 1, far - 1), 3: (edge + 1, u, edge + 1, u + wide - 1)}[face]
            b.pane(ends[0], y, ends[1], ends[2], y + tall - 1, ends[3])
    # the millstones, sacks and a ladder on the ground floor
    m = int(C)
    for y in range(2, 9):
        for z in range(size):
            for x in range(size):
                far = ((x - m) ** 2 + (z - m - 4) ** 2) ** 0.5
                if far < (9.5 if y < 7 else 8.2) and not (y == 5):
                    b.set(x, y, z, "dark_y" if y < 5 else "stone_trim")
                elif y == 5 and far < 7:
                    b.set(x, y, z, "straw")
    for x, z in ((m - 17, m - 6), (m - 18, m), (m - 16, m + 6), (m + 14, m + 12)):
        b.box(x, 2, z, x + 3, 7, z + 3, "linen")
        b.box(x + 1, 8, z + 1, x + 2, 8, z + 2, "linen")
        b.set(x + 1, 9, z + 1, "rope")
    for base, top, x in ((2, FLOOR_1 + 6, m + 13), (FLOOR_1 + 1, FLOOR_2 + 6, m - 16)):
        b.clear(x - 1, top - 6, m - 6, x + 6, top - 6, m - 1)
        for y in range(base, top):
            b.set(x, y, m - 6, "beam_y")
            b.set(x + 5, y, m - 6, "beam_y")
            if y % 3 == 0:
                b.box(x + 1, y, m - 6, x + 4, y, m - 6, "beam_x")
    # the cap: boards bent over a round roof, ridge towards the sails
    half, z0, z1 = 25, low + 2, size - 1 - low - 2
    for y in range(TOWER, TOP):
        up = y - TOWER
        wide = half if up < 6 else half * (1 - ((up - 6) / (TOP - TOWER - 5)) ** 2.1) ** 0.6
        wide = int(wide)
        for z in range(z0, z1 + 1):
            for x in range(int(C) - wide, int(C) + wide + 1):
                off = abs(x - int(C))
                edge = off > wide - 2 or z in (z0, z0 + 1, z1, z1 - 1) or up < 2 and ring(x, z) > 14
                above = up > 5 and off > half * (1 - max(0.0, ((up - 4) / (TOP - TOWER - 5))) ** 2.1) ** 0.6 - 1 if up + 1 < TOP - TOWER else True
                if edge or above:
                    b.set(x, y, z, "barn_y" if z in (z0, z1) or up < 6 else "barn_z")
        # rims stick out at both ends
        for z in (z0 - 1, z1 + 1):
            for side in (-1, 1):
                if up >= 5:
                    for k in range(3):
                        x = int(C) + side * max(0, wide - k)
                        b.set(x, y, z, "dark_y")
    b.box(int(C) - half - 1, TOWER, z0 - 1, int(C) + half + 1, TOWER + 1, z1 + 1, lambda x, y, z: "dark_x" if z in (z0 - 1, z1 + 1) else ("dark_z" if abs(x - int(C)) > half - 2 or z in (z0, z0 + 1, z1 - 1, z1) else ("floor_x" if y == TOWER else None)))
    b.box(m, 9, m + 4, m + 1, TOP - 4, m + 5, "dark_y")
    b.box(m, TOP - 3, z0 + 1, m + 1, TOP - 3, z1 - 1, "dark_z")
    # the shaft that carries the sails
    hub = 87
    b.box(m - 1, hub - 1, z0 - 4, m + 1, hub + 1, z1 - 6, "iron")
    b.box(m - 7, hub - 7, m, m + 7, hub + 7, m + 1, lambda x, y, z: "beam_y" if 4 < ((x - m) ** 2 + (y - hub) ** 2) ** 0.5 < 7.6 else ("dark_x" if y == hub or x == m else None))
    b.part(sails(), (m + 0.5, hub + 0.5, z0 - 4), (0, 0, 1))
    b.save()


if __name__ == "__main__":
    main()
