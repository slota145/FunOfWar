"""Builds the soldier, his rifle and his shovel, after docs/references.

    blender -b --python-exit-code 1 -P tools/blender/soldier.py

Writes assets/models/{soldier,rifle,shovel}.glb.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector  # noqa: E402

from shapes import Model, low_poly_faces, oval, rgb, rotation, shade, write_glb  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "models")

WOOL = rgb("7f7a48")
WOOL_DARK = rgb("6b673c")
TROUSER = rgb("716c3f")
WRAP = rgb("83744f")
CANVAS = rgb("9b8d63")
LEATHER = rgb("7a4a2c")
BOOT = rgb("6a3f29")
SOLE = rgb("33261d")
HELMET = rgb("667052")
SKIN = rgb("e0a57c")
NOSE = rgb("d98e68")
HAIR = rgb("4a2f20")
BRASS = rgb("c09a45")
STEEL = rgb("6f7678")
GUNMETAL = rgb("454b50")
WOOD = rgb("9a5f33")
EYE = rgb("1f1a18")

BONES = {
    "hips": (None, (0, 0.70, 0)),
    "chest": ("hips", (0, 0.88, 0)),
    "head": ("chest", (0, 1.29, 0)),
}
for side, x in (("l", -1), ("r", 1)):
    BONES["arm_" + side] = ("chest", (0.225 * x, 1.19, 0))
    BONES["forearm_" + side] = ("arm_" + side, (0.225 * x, 0.955, 0))
    BONES["hand_" + side] = ("forearm_" + side, (0.225 * x, 0.72, 0))
    BONES["thigh_" + side] = ("hips", (0.115 * x, 0.67, 0))
    BONES["shin_" + side] = ("thigh_" + side, (0.115 * x, 0.38, 0))
    BONES["foot_" + side] = ("shin_" + side, (0.115 * x, 0.11, 0))


# height, half width, half depth, shift: soldiers.py gives other people other heads and bodies
SKULL = [(1.300, 0.070, 0.070, -0.035), (1.325, 0.115, 0.108, -0.025), (1.385, 0.146, 0.140, -0.012),
         (1.450, 0.155, 0.150, -0.005), (1.530, 0.155, 0.152, 0), (1.620, 0.140, 0.140, 0)]
TORSO = [(0.625, 0.238, 0.188), (0.735, 0.226, 0.176), (0.850, 0.202, 0.158), (0.950, 0.206, 0.160),
         (1.080, 0.218, 0.166), (1.180, 0.216, 0.156), (1.245, 0.170, 0.128), (1.280, 0.105, 0.098)]


def skull(m, skin=SKIN, hair=HAIR, rows=SKULL, neck=0.0, top=1.560):
    """skin: one colour, or one per band from the chin up; top: how high the hair goes under the hat."""
    m.loft([oval(y, a, b, 0, z, 12, 2.7) for y, a, b, z in rows], skin, "head", jitter=0.03)
    skin = skin[-1] if isinstance(skin, list) else skin
    m.loft([oval(y, a + neck, a + neck, 0, 0.01, 8) for y, a in ((1.235, 0.085), (1.34, 0.078))], shade(skin, -0.12),
           "head")
    # hair: a cap around the back of the head
    m.loft([oval(y, a, b, 0, 0.035, 12, 2.7) for y, a, b in
            ((1.395, 0.110, 0.105), (1.425, 0.150, 0.132), (top, 0.160, 0.135))], hair, "head")


def ear(m, x, skin=SKIN):
    m.box((0.165 * x, 1.465, 0.005), (0.035, 0.085, 0.055), shade(skin, -0.06), "head", (0, 12 * x, 6 * x), (1.1, 1.2))


def eye(m, x):
    m.tube([(0.062 * x, 1.497, -0.150), (0.062 * x, 1.497, -0.160)], (0.013, 0.019), EYE, "head", 6, jitter=0)


def nose(m, color=NOSE, wide=1.0, long=1.0):
    """Narrow on top, a proper potato at the bottom."""
    rows = [[(-0.016, 1.525, -0.145), (0.016, 1.525, -0.145), (0.012, 1.525, -0.160), (-0.012, 1.525, -0.160)],
            [(-0.030, 1.465, -0.140), (0.030, 1.465, -0.140), (0.020, 1.465, -0.200), (-0.020, 1.465, -0.200)],
            [(-0.034, 1.445, -0.140), (0.034, 1.445, -0.140), (0.021, 1.440, -0.196), (-0.021, 1.440, -0.196)],
            [(-0.022, 1.432, -0.140), (0.022, 1.432, -0.140), (0.012, 1.432, -0.172), (-0.012, 1.432, -0.172)]]
    m.loft([[(x * wide, y, -0.140 + (z + 0.140) * long) for x, y, z in row] for row in rows], color, "head",
           jitter=0.03)


def head(m):
    skull(m)
    for x in (-1, 1):
        ear(m, x)
        eye(m, x)
        m.box((0.066 * x, 1.538, -0.152), (0.070, 0.020, 0.024), HAIR, "head", (0, 0, -7 * x))
        m.tube([(0.0, 1.426, -0.163), (0.040 * x, 1.424, -0.166), (0.075 * x, 1.408, -0.156), (0.103 * x, 1.388, -0.138)],
               [(0.016, 0.020), (0.022, 0.026), (0.018, 0.020), (0.004, 0.005)], HAIR, "head", 6)
        strap = [(0.158 * x, 1.555, -0.045), (0.163 * x, 1.440, -0.045), (0.140 * x, 1.360, -0.060),
                 (0.090 * x, 1.310, -0.085), (0, 1.293, -0.100)]
        m.ribbon(strap, [(x, 0, 0), (x, 0, 0), (x, -0.5, 0), (x, -1.4, -0.2), (0, -1, -0.2)], 0.024, 0.007,
                 LEATHER, "head")
        m.box((0.166 * x, 1.405, -0.050), (0.012, 0.030, 0.034), BRASS, "head", (0, 0, -8 * x))
    m.box((0, 1.381, -0.143), (0.055, 0.010, 0.012), shade(NOSE, -0.25), "head")
    nose(m)
    # helmet, pushed a little to the back of the head
    tilt = rotation((11, 0, 0))
    middle = Vector((0, 1.525, 0.012))

    def ring(y, a, b, z=0.0):
        return [middle + tilt @ (p - Vector((0, 0, 0))) for p in oval(y, a, b, 0, z, 16)]
    m.loft([ring(-0.012, 0.212, 0.232), ring(0.004, 0.214, 0.234), ring(0.042, 0.182, 0.200), ring(0.098, 0.172, 0.190),
            ring(0.150, 0.148, 0.164), ring(0.190, 0.108, 0.120), ring(0.213, 0.052, 0.058)],
           [shade(HELMET, -0.12), shade(HELMET, -0.03), HELMET, HELMET, shade(HELMET, 0.03), shade(HELMET, 0.06)],
           "head", bottom=shade(HELMET, -0.45), jitter=0.045)
    m.loft([ring(0.036, 0.189, 0.208), ring(0.052, 0.185, 0.203)], LEATHER, "head")


def collar(m, color):
    m.loft([oval(y, a, b, 0, 0.012, 10) for y, a, b in ((1.250, 0.118, 0.112), (1.318, 0.100, 0.098))],
           shade(color, 0.04), "chest")


def collar_point(m, x, color):
    flap = [(0.006, 1.300, -0.094), (0.092, 1.318, -0.050), (0.125, 1.262, -0.100), (0.075, 1.205, -0.166),
            (0.012, 1.262, -0.128)]
    front = [Vector((px * x, py, pz - 0.006)) for px, py, pz in flap]
    m.loft([[p + Vector((0, -0.006, 0.02)) for p in front], front], shade(color, 0.07), "chest")


def shoulder_tab(m, x, color):
    m.box((0.196 * x, 1.247, 0), (0.105, 0.016, 0.052), shade(color, 0.09), "chest", (0, 0, -30 * x))


def torso(m):
    m.loft([oval(y, a, b, 0, 0, 14, 2.8) for y, a, b in TORSO], [WOOL_DARK] + [WOOL] * 6, ["hips"] * 3 + ["chest"] * 5,
           bottom=shade(WOOL, -0.5))
    collar(m, WOOL)
    for x in (-1, 1):
        collar_point(m, x, WOOL)
        # chest and skirt pockets
        for at, size, bone, lean in (((0.112 * x, 1.075, -0.164), (0.105, 0.120, 0.022), "chest", 4),
                                     ((0.135 * x, 0.720, -0.170), (0.120, 0.105, 0.024), "hips", 7)):
            m.box(at, size, shade(WOOL, -0.05), bone, (lean, 10 * -x, 0), bevel=0.010)
            top = Vector(at) + Vector((0, size[1] * 0.36, -0.010))
            m.box(top, (size[0] + 0.008, 0.042, 0.020), shade(WOOL, 0.05), bone, (lean, 10 * -x, 0), bevel=0.008)
            m.box(top + Vector((0, -0.010, -0.012)), (0.018, 0.018, 0.010), BRASS, bone, bevel=0.004)
        # leather straps over the shoulders
        path = [(0.108, 0.890, -0.166), (0.118, 1.060, -0.176), (0.122, 1.180, -0.166), (0.124, 1.262, -0.075),
                (0.122, 1.268, 0.040), (0.115, 1.170, 0.150)]
        out = [(0, 0, -1), (0, 0, -1), (0, 0.4, -1), (0, 1, -0.4), (0, 1, 0.3), (0, 0.4, 1)]
        m.ribbon([(px * x, py, pz) for px, py, pz in path], out, 0.036, 0.009, LEATHER, "chest")
        m.box((0.111 * x, 0.935, -0.182), (0.044, 0.034, 0.010), BRASS, "chest", bevel=0.005)
        shoulder_tab(m, x, WOOL)
        # ammunition pouches
        for px, turn in ((0.097, 4), (0.180, 34)):
            z = -0.182 if px < 0.15 else -0.150
            lean = (0, -turn * x, 0)
            m.box((px * x, 0.855, z), (0.074, 0.092, 0.062), LEATHER, "hips", lean, bevel=0.008)
            top = Vector((px * x, 0.878, z)) + rotation(lean) @ Vector((0, 0, -0.028))
            m.box(top, (0.080, 0.050, 0.018), shade(LEATHER, 0.10), "hips", lean, bevel=0.008)
            m.box(top + rotation(lean) @ Vector((0, -0.014, -0.010)), (0.016, 0.016, 0.010), BRASS, "hips", lean,
                  bevel=0.004)
    m.box((0, 0.955, -0.163), (0.012, 0.560, 0.012), shade(WOOL, -0.14), "chest")
    for y in (1.190, 1.110, 1.030, 0.950):
        m.tube([(0.004, y, -0.160), (0.004, y, -0.180)], 0.012, BRASS, "chest", 6)
    m.loft([oval(y, a, b, 0, 0, 14, 2.8) for y, a, b in ((0.832, 0.214, 0.170), (0.882, 0.213, 0.169))], LEATHER, "hips")
    m.box((0, 0.857, -0.176), (0.074, 0.062, 0.016), BRASS, "hips", bevel=0.008)
    m.box((0, 0.857, -0.182), (0.040, 0.030, 0.014), LEATHER, "hips")


def pack(m):
    m.box((0, 1.045, 0.235), (0.300, 0.270, 0.150), CANVAS, "chest", (0, 180, 0), (0.94, 1), bevel=0.020)
    m.box((0, 1.115, 0.300), (0.292, 0.145, 0.044), shade(CANVAS, 0.07), "chest", (0, 180, 0), bevel=0.016)
    for x in (-1, 1):
        m.box((0.170 * x, 1.010, 0.235), (0.050, 0.140, 0.105), shade(CANVAS, -0.04), "chest", (0, 180, 0), bevel=0.012)
        m.box((0.174 * x, 1.060, 0.235), (0.054, 0.045, 0.112), shade(CANVAS, 0.07), "chest", (0, 180, 0), bevel=0.008)
    m.ribbon([(-0.065, 1.150, 0.328), (-0.065, 0.990, 0.324)], [(0, 0, 1)] * 2, 0.026, 0.007, LEATHER, "chest")
    m.box((-0.065, 1.040, 0.333), (0.036, 0.032, 0.010), BRASS, "chest")
    # the blanket roll: a spiral on both ends
    roll = Vector((0, 1.225, 0.225))
    for r, half, look in ((0.072, 0.208, CANVAS), (0.052, 0.211, shade(CANVAS, -0.35)), (0.038, 0.214, CANVAS),
                          (0.020, 0.217, shade(CANVAS, -0.35))):
        color = shade(look, 0.10) if look == CANVAS else look
        m.tube([roll + Vector((-half, 0, 0)), roll + Vector((half, 0, 0))], r, color, "chest", 10)
    for x in (-0.09, 0.09):
        m.tube([roll + Vector((x - 0.013, 0, 0)), roll + Vector((x + 0.013, 0, 0))], 0.078, LEATHER, "chest", 10)
    # the small shovel on the pack and the canteen on the belt
    m.tube([(0.075, 1.120, 0.340), (0.075, 0.900, 0.340)], 0.012, WOOD, "chest", 6)
    blade = [(-0.045, 0), (0.045, 0), (0.045, -0.085), (0, -0.140), (-0.045, -0.085)]
    m.loft([[(0.075 + px, 0.915 + py, z) for px, py in blade] for z in (0.334, 0.347)], STEEL, "chest")
    m.box((0.075, 1.020, 0.340), (0.044, 0.026, 0.034), shade(CANVAS, 0.05), "chest")
    can = [(0.655, 0.034, 0.050), (0.675, 0.046, 0.068), (0.760, 0.046, 0.068), (0.795, 0.030, 0.042), (0.806, 0.016, 0.016)]
    m.loft([oval(y, a, b, -0.235, 0.105, 8) for y, a, b in can], shade(CANVAS, -0.08), "hips")
    m.loft([oval(y, 0.018, 0.018, -0.235, 0.105, 8) for y in (0.800, 0.832)], GUNMETAL, "hips")


def arm(m, side):
    x = 1 if side == "r" else -1
    c = 0.225 * x
    up, low = "arm_" + side, "forearm_" + side
    rows = [(1.262, 0.035, 0.040, up), (1.245, 0.066, 0.070, up), (1.195, 0.083, 0.086, up), (1.090, 0.079, 0.082, up),
            (1.000, 0.074, 0.078, up), (0.955, 0.073, 0.077, {up: 0.5, low: 0.5}), (0.910, 0.072, 0.075, low),
            (0.830, 0.071, 0.073, low), (0.760, 0.070, 0.072, low)]
    m.loft([oval(y, a, b, c - 0.012 * x * (y > 1.24), 0, 10) for y, a, b, _ in rows], WOOL, [r[3] for r in rows])
    m.loft([oval(y, a, a + 0.002, c, 0, 10) for y, a in ((0.790, 0.080), (0.722, 0.077))], shade(WOOL, 0.06), low,
           bottom=shade(WOOL, -0.5))
    palm(m, side)


def palm(m, side, color=SKIN):
    """A hand ready to hold things: the fingers curl towards the body."""
    x = 1 if side == "r" else -1
    c, hand = 0.225 * x, "hand_" + side
    m.loft([oval(y, a, b, c, z, 8, 2.6) for y, a, b, z in ((0.735, 0.030, 0.036, 0), (0.700, 0.034, 0.048, 0),
            (0.640, 0.033, 0.054, 0))], color, hand, jitter=0.03)
    for i in range(4):
        z = -0.041 + i * 0.027
        long = (0.050, 0.058, 0.056, 0.046)[i]
        m.box((c + 0.004 * x, 0.645 - long / 2, z), (0.034, long, 0.024), shade(color, -0.02 * (i % 2)), hand,
              (0, 0, -9 * x))
        m.box((c - 0.012 * x, 0.640 - long - 0.012, z), (0.030, 0.046, 0.022), color, hand, (0, 0, -48 * x))
    m.box((c - 0.018 * x, 0.665, -0.062), (0.030, 0.070, 0.028), color, hand, (28, 0, -16 * x), (1.2, 1.2))


def leg(m, side):
    x = 0.115 if side == "r" else -0.115
    up, low = "thigh_" + side, "shin_" + side
    rows = [(0.735, 0.092, 0.112, up), (0.650, 0.103, 0.126, up), (0.520, 0.094, 0.112, up),
            (0.430, 0.094, 0.108, up), (0.380, 0.102, 0.116, {up: 0.5, low: 0.5}), (0.335, 0.104, 0.118, low),
            (0.302, 0.074, 0.082, low)]
    m.loft([oval(y, a, b, x, 0, 10) for y, a, b, _ in rows], TROUSER, [r[3] for r in rows])
    # cloth wrapped around the shins
    bands = 5
    for i in range(bands):
        y = 0.312 - i * 0.040
        r = 0.073 - i * 0.0025
        lean = 0.010 * (1 if i % 2 else -1)
        rings = []
        for dy, k in ((0, 1.0), (-0.046, 1.05)):
            ring = oval(y + dy, r * k, r * 1.08 * k, x, 0.004, 10)
            rings.append([p + Vector((0, (p.x - x) / r * lean, 0)) for p in ring])
        m.loft(rings, shade(WRAP, 0.05 if i % 2 else -0.10), low)
    boot(m, side)


def boot(m, side, color=BOOT, sole=SOLE):
    x = 0.115 if side == "r" else -0.115
    foot = "foot_" + side
    rows = [(0.082, 0.050, 0.105), (0.050, 0.064, 0.140), (-0.030, 0.066, 0.148), (-0.080, 0.070, 0.112),
            (-0.140, 0.077, 0.088), (-0.185, 0.066, 0.070), (-0.205, 0.038, 0.050)]
    m.loft([[(x + sx * w, y, z) for sx, w, y in ((-1, w, 0.018), (1, w, 0.018), (1, w, h * 0.55), (1, w * 0.62, h),
            (-1, w * 0.62, h), (-1, w, h * 0.55))] for z, w, h in rows], color, foot, jitter=0.07)
    m.loft([[(x + sx * (w + 0.007), y, z * 1.02) for sx, y in ((-1, 0), (1, 0), (1, 0.022), (-1, 0.022))]
            for z, w, _ in rows], sole, foot)
    for i in range(3):
        m.box((x, 0.140 - i * 0.014, -0.052 - i * 0.020), (0.062 - i * 0.004, 0.008, 0.010), sole, foot, (-35, 0, 0))


def rifle():
    """Held along -z, the origin at the grip."""
    m = Model({})
    stock = [(0.330, -0.105, 0.020, 0.018), (0.300, -0.108, 0.022, 0.021), (0.110, -0.050, 0.020, 0.019),
             (0.030, -0.030, 0.020, 0.017), (-0.020, -0.022, 0.030, 0.021), (-0.200, -0.016, 0.028, 0.021),
             (-0.470, -0.004, 0.024, 0.016)]
    m.loft([[(sx * w, y, z) for sx, y in ((-1, lo), (1, lo), (1, hi), (-1, hi))] for z, lo, hi, w in stock], WOOD, "")
    m.box((0, -0.043, 0.334), (0.040, 0.128, 0.012), GUNMETAL, "")
    m.tube([(0, 0.034, 0.060), (0, 0.034, -0.180)], 0.017, GUNMETAL, "", 8)
    m.tube([(0, 0.032, -0.170), (0, 0.032, -0.640)], [0.013, 0.009], GUNMETAL, "", 8)
    m.box((0, -0.044, -0.090), (0.026, 0.062, 0.085), GUNMETAL, "", (8, 0, 0))
    m.tube([(0.010, 0.032, 0.030), (0.055, 0.020, 0.034)], 0.007, STEEL, "", 6)
    m.box((0.060, 0.016, 0.035), (0.020, 0.020, 0.020), STEEL, "", bevel=0.005)
    m.tube([(0, -0.020, 0.030), (0, -0.056, 0.020), (0, -0.056, -0.030), (0, -0.018, -0.040)], 0.005, GUNMETAL, "", 5)
    for z in (-0.300, -0.455):
        m.box((0, 0.012, z), (0.040, 0.058, 0.022), GUNMETAL, "")
    m.box((0, 0.058, -0.615), (0.008, 0.032, 0.014), GUNMETAL, "")
    m.box((0, 0.058, -0.110), (0.020, 0.018, 0.050), GUNMETAL, "", (6, 0, 0))
    return m


def shovel():
    """A full-size trench shovel: the blade towards -z, the origin in the middle of the handle."""
    m = Model({})
    m.tube([(0, 0, 0.420), (0, 0, -0.360)], 0.016, WOOD, "", 7)
    m.tube([(-0.065, 0, 0.430), (0.065, 0, 0.430)], 0.019, WOOD, "", 7)
    m.tube([(0, 0, -0.300), (0, 0.004, -0.450)], [0.021, 0.017], GUNMETAL, "", 7)
    blade = [(-0.095, -0.420), (0.095, -0.420), (0.095, -0.580), (0.055, -0.655), (0, -0.690), (-0.055, -0.655), (-0.095, -0.580)]
    m.loft([[(x, y + abs(x) * 0.18, z) for x, z in blade] for y in (-0.008, 0.006)], STEEL, "")
    return m


def main():
    os.makedirs(OUT, exist_ok=True)
    soldier = Model(BONES)
    for side in ("l", "r"):
        leg(soldier, side)
    torso(soldier)
    pack(soldier)
    for side in ("l", "r"):
        arm(soldier, side)
    head(soldier)
    for name, model, bones in (("soldier", soldier, BONES), ("rifle", rifle(), None), ("shovel", shovel(), None)):
        write_glb(os.path.join(OUT, name + ".glb"), name, low_poly_faces(model), bones)


if __name__ == "__main__":
    main()
