"""A stone bridge with three arches: the road runs along z, the deck rises a little towards the middle."""
from voxels import Build

WIDE, LONG = 72, 140
RAIL = 4        # thickness of a parapet
DECK = 17       # height of the deck at both ends; the game puts the bridge 1.6 m into the river


def deck(z):
    k = (z - (LONG - 1) / 2) / (LONG / 2)
    return DECK + round(4.4 * (1 - k * k))


def arch(z):
    """How high the opening under the bridge is here; 0 inside a pillar."""
    for middle, half in ((26, 17), (70, 20), (114, 17)):
        k = (z + 0.5 - middle) / half
        if abs(k) < 1:
            return round((13 if half == 17 else 16) * (1 - k * k) ** 0.5)
    return 0


def main():
    b = Build("bridge", (WIDE, 34, LONG), margin=2, seed=5)
    for z in range(LONG):
        top, hole = deck(z), arch(z)
        for x in range(WIDE):
            rail = x < RAIL or x >= WIDE - RAIL
            for y in range(hole, top + 1):
                name = "stone"
                if y > top - 1:
                    name = "stone_light" if (x * 7 + z * 13 + (x * z) % 5) % 6 else "stone_trim"
                if rail and y <= hole + 1 and hole:
                    name = "stone_trim"  # the ring of an arch
                b.set(x, y, z, name)
            if rail:
                post = z % 23 < 4
                for y in range(top + 1, top + (9 if post else 7)):
                    b.set(x, y, z, "stone_light" if post else "stone")
                if not post:
                    b.set(x, top + 6, z, "stone_trim")
    b.save()


if __name__ == "__main__":
    main()
