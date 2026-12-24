"""Builds the other weapons and supplies from docs/references/weapons.jpg.

    blender -b --python-exit-code 1 -P tools/blender/weapons.py

Hand weapons point along -z with the origin at the grip. The gun stands on y = 0; its barrel is a separate
model with the origin at the breech, so that it can recoil: it goes 0.88 m above the ground.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapes import Model, low_poly_faces, rgb, shade, write_glb  # noqa: E402
from soldier import BRASS, GUNMETAL, OUT, STEEL, WOOD  # noqa: E402

GREEN = rgb("767a4c")
RUBBER = rgb("47433c")
COPPER = rgb("a8573c")
CRATE = rgb("a5713f")
ROPE = rgb("c0a06a")


def profile(m, sections, color):
    """A stock: rectangles along z, each (z, bottom, top, half width)."""
    m.loft([[(-w, lo, z), (w, lo, z), (w, hi, z), (-w, hi, z)] for z, lo, hi, w in sections], color, "")


def guard(m, z, y):
    m.tube([(0, y, z + 0.035), (0, y - 0.040, z + 0.025), (0, y - 0.040, z - 0.020), (0, y, z - 0.032)], 0.005,
           GUNMETAL, "", 5)


def submachine_gun():
    m = Model({})
    profile(m, [(0.330, -0.120, -0.005, 0.018), (0.300, -0.120, 0.000, 0.021), (0.160, -0.045, 0.012, 0.020),
                (0.060, -0.018, 0.012, 0.018)], WOOD)
    m.box((0, -0.063, 0.334), (0.038, 0.118, 0.010), GUNMETAL, "")
    m.box((0, 0.035, -0.020), (0.044, 0.055, 0.330), GUNMETAL, "", (0, 180, 0), bevel=0.008)
    m.box((0, 0.000, -0.030), (0.034, 0.030, 0.200), shade(GUNMETAL, 0.08), "")
    m.box((0, -0.050, 0.022), (0.032, 0.105, 0.046), WOOD, "", (-16, 0, 0), (0.95, 0.8))
    m.box((0, -0.090, -0.110), (0.026, 0.205, 0.042), shade(GUNMETAL, -0.05), "")
    guard(m, -0.030, -0.012)
    m.tube([(0, 0.040, -0.180), (0, 0.040, -0.450)], [0.014, 0.011], GUNMETAL, "", 8)
    m.tube([(0, 0.040, -0.440), (0, 0.040, -0.475)], 0.016, GUNMETAL, "", 8)
    m.box((0, 0.014, -0.290), (0.040, 0.036, 0.180), WOOD, "", (0, 180, 0), bevel=0.008)
    m.box((0, 0.068, -0.440), (0.008, 0.028, 0.014), GUNMETAL, "")
    m.box((0, 0.074, 0.105), (0.022, 0.024, 0.045), GUNMETAL, "", taper=(0.8, 0.4))
    m.box((0.028, 0.040, -0.060), (0.020, 0.014, 0.014), STEEL, "")
    return m


def machine_gun():
    m = Model({})
    profile(m, [(0.330, -0.085, 0.045, 0.019), (0.300, -0.085, 0.046, 0.022), (0.150, -0.035, 0.040, 0.021),
                (0.070, -0.015, 0.045, 0.021)], WOOD)
    m.box((0, -0.020, 0.334), (0.040, 0.134, 0.012), GUNMETAL, "")
    m.box((0, 0.030, -0.080), (0.050, 0.078, 0.320), GUNMETAL, "", (0, 180, 0), bevel=0.010)
    m.box((0, 0.012, -0.340), (0.036, 0.038, 0.220), shade(GUNMETAL, 0.07), "", (0, 180, 0), bevel=0.007)
    m.box((0, -0.062, 0.030), (0.032, 0.105, 0.044), WOOD, "", (-14, 0, 0), (0.95, 0.85))
    guard(m, -0.030, -0.006)
    # the curved magazine on top
    rings = []
    for i in range(5):
        a = 0.10 + i * 0.13
        y, z = 0.060 + 0.190 * i / 4, -0.120 - 0.060 * (i / 4) ** 1.6
        dy, dz = -math.sin(a) * 0.036, math.cos(a) * 0.036
        rings.append([(-0.014, y + dy, z - dz), (0.014, y + dy, z - dz), (0.014, y - dy, z + dz), (-0.014, y - dy, z + dz)])
    m.loft(rings, shade(GUNMETAL, -0.08), "")
    m.tube([(0, 0.045, -0.230), (0, 0.045, -0.700)], [0.018, 0.012], GUNMETAL, "", 8)
    m.tube([(0, 0.045, -0.690), (0, 0.045, -0.775)], [0.012, 0.022], GUNMETAL, "", 8)
    m.box((0, 0.076, -0.680), (0.008, 0.034, 0.014), GUNMETAL, "")
    m.box((0, 0.086, 0.040), (0.022, 0.040, 0.012), GUNMETAL, "")
    m.tube([(0, 0.055, -0.330), (0, 0.100, -0.315)], 0.008, GUNMETAL, "", 6)
    m.tube([(0, 0.112, -0.330), (0, 0.128, -0.225)], 0.016, WOOD, "", 7)
    for x in (-1, 1):
        m.tube([(0.006 * x, 0.030, -0.500), (0.095 * x, -0.200, -0.520)], 0.009, GUNMETAL, "", 6)
        m.box((0.098 * x, -0.205, -0.520), (0.034, 0.010, 0.050), GUNMETAL, "")
    m.box((0, 0.028, -0.500), (0.034, 0.030, 0.030), STEEL, "")
    return m


def gun_carriage():
    m = Model({})
    m.tube([(-0.60, 0.42, 0), (0.60, 0.42, 0)], 0.045, shade(GREEN, -0.25), "", 8)
    for x in (-1, 1):
        rim = lambda r, dx: [(x * 0.62 + dx, 0.42 + r * math.sin(math.tau * i / 14), r * math.cos(math.tau * i / 14))
                             for i in range(14)]
        # a tyre with a hole: outside, tread, inside
        rings = [rim(0.31, -0.055), rim(0.40, -0.060), rim(0.42, -0.030), rim(0.42, 0.030), rim(0.40, 0.060),
                 rim(0.31, 0.055)]
        verts = [p for ring in rings for p in ring]
        faces = [(r * 14 + i, r * 14 + (i + 1) % 14, ((r + 1) % 6) * 14 + (i + 1) % 14, ((r + 1) % 6) * 14 + i)
                 for r in range(6) for i in range(14)]
        m.add(verts, faces, RUBBER, "")
        rings = [rim(0.262, -0.035), rim(0.316, -0.035), rim(0.316, 0.035), rim(0.262, 0.035)]
        verts = [p for ring in rings for p in ring]
        faces = [(r * 14 + i, r * 14 + (i + 1) % 14, ((r + 1) % 4) * 14 + (i + 1) % 14, ((r + 1) % 4) * 14 + i)
                 for r in range(4) for i in range(14)]
        m.add(verts, faces, GREEN, "")
        for i in range(8):
            a = math.tau * i / 8
            m.tube([(x * 0.62, 0.42 + math.sin(a) * r, math.cos(a) * r) for r in (0.05, 0.275)], [0.026, 0.019],
                   shade(GREEN, 0.05), "", 5)
        m.tube([(x * 0.62 - 0.065, 0.42, 0), (x * 0.62 + 0.065, 0.42, 0)], 0.085, shade(GREEN, 0.10), "", 9)
        m.tube([(x * 0.62 - 0.085, 0.42, 0), (x * 0.62 + 0.085, 0.42, 0)], 0.040, shade(GREEN, -0.15), "", 7)
        # split trail with spades and handles
        m.tube([(0.16 * x, 0.42, 0.05), (0.27 * x, 0.36, 0.55), (0.56 * x, 0.13, 1.85)], [0.075, 0.068, 0.050], GREEN, "", 6)
        m.box((0.575 * x, 0.080, 1.90), (0.24, 0.22, 0.035), shade(GREEN, -0.1), "", (28, 14 * x, 0))
        m.tube([(0.50 * x, 0.19, 1.62), (0.49 * x, 0.29, 1.66), (0.53 * x, 0.27, 1.82), (0.55 * x, 0.17, 1.82)], 0.014,
               shade(GREEN, -0.2), "", 5)
        # the shield, two bent wings with a folded top
        wing = [(0.085, 0.50), (0.56, 0.50), (0.62, 0.62), (0.62, 1.12), (0.52, 1.22), (0.085, 1.22)]
        lean = lambda px, py: -0.24 + (py - 0.5) * 0.18 + max(0, px - 0.30) * 0.35
        m.loft([[(px * x, py, lean(px, py) + dz) for px, py in wing] for dz in (0, 0.028)], GREEN, "")
        top = [(0.085, 1.21), (0.52, 1.21), (0.46, 1.36), (0.085, 1.36)]
        m.loft([[(px * x, py, lean(px, 1.21) + (py - 1.21) * 0.75 + dz) for px, py in top] for dz in (0, 0.028)],
               shade(GREEN, 0.05), "")
        for px, py in ((0.16, 0.58), (0.54, 0.58), (0.54, 1.10), (0.16, 1.14)):
            z = lean(px, py)
            m.tube([(px * x, py, z + 0.005), (px * x, py, z - 0.014)], 0.016, shade(GREEN, -0.25), "", 6)
        m.box((0.115 * x, 0.72, 0.03), (0.045, 0.42, 0.26), shade(GREEN, -0.08), "", taper=(1, 0.6))
    m.box((0, 0.48, 0.03), (0.32, 0.14, 0.34), shade(GREEN, -0.12), "")
    # the aiming wheel and the gunner's sight on the left
    m.tube([(-0.14, 0.80, 0.10), (-0.26, 0.80, 0.16)], 0.014, STEEL, "", 6)
    m.tube([(-0.255, 0.80, 0.150), (-0.265, 0.80, 0.175)], 0.080, STEEL, "", 9)
    m.box((-0.20, 1.06, 0.02), (0.060, 0.090, 0.090), GUNMETAL, "")
    m.tube([(-0.20, 1.09, 0.05), (-0.20, 1.09, 0.14)], 0.022, GUNMETAL, "", 7)
    return m


def gun_barrel():
    m = Model({})
    m.box((0, 0, 0.10), (0.200, 0.220, 0.300), GUNMETAL, "", (0, 180, 0), bevel=0.025)
    m.tube([(0, 0, 0.262), (0, 0, 0.270)], 0.052, shade(GUNMETAL, -0.55), "", 9)
    m.tube([(0.10, 0.03, 0.12), (0.17, 0.03, 0.14), (0.18, 0.09, 0.17)], 0.014, STEEL, "", 6)
    m.tube([(0, 0, -0.04), (0, 0, -0.75), (0, 0, -0.76), (0, 0, -1.95)], [0.082, 0.074, 0.060, 0.046], GREEN, "", 10)
    m.tube([(0, 0, -0.62), (0, 0, -0.74)], 0.092, shade(GREEN, 0.06), "", 10)
    m.tube([(0, -0.135, 0.06), (0, -0.135, -0.86)], 0.048, shade(GREEN, -0.08), "", 8)
    m.tube([(0, -0.135, -0.84), (0, -0.135, -0.90)], 0.060, shade(GREEN, -0.2), "", 8)
    m.box((0, -0.075, -0.68), (0.070, 0.120, 0.070), shade(GREEN, -0.05), "")
    # muzzle brake: three rings and side plates, with gaps for the blast
    for z, r in ((-1.955, 0.074), (-2.065, 0.082), (-2.175, 0.078)):
        m.tube([(0, 0, z), (0, 0, z - 0.040)], r, GUNMETAL, "", 8)
    for y in (-0.062, 0.062):
        m.box((0, y, -2.085), (0.075, 0.026, 0.230), GUNMETAL, "")
    m.tube([(0, 0, -1.94), (0, 0, -2.17)], 0.034, shade(GUNMETAL, -0.5), "", 8)
    m.tube([(0, 0, -2.214), (0, 0, -2.218)], 0.040, shade(GUNMETAL, -0.75), "", 8)
    return m


def shell(whole):
    """Along -z; the spent case is the same thing without the projectile."""
    m = Model({})
    m.tube([(0, 0, 0.250), (0, 0, 0.236)], 0.050, BRASS, "", 10)
    m.tube([(0, 0, 0.238), (0, 0, 0.228)], 0.040, shade(BRASS, -0.3), "", 10)
    m.tube([(0, 0, 0.230), (0, 0, 0.010), (0, 0, -0.030), (0, 0, -0.080)], [0.047, 0.044, 0.035, 0.034], BRASS, "", 10)
    if whole:
        m.tube([(0, 0, -0.078), (0, 0, -0.092)], 0.036, COPPER, "", 10)
        m.tube([(0, 0, -0.090), (0, 0, -0.150), (0, 0, -0.205)], [0.033, 0.033, 0.021], STEEL, "", 10)
        m.tube([(0, 0, -0.203), (0, 0, -0.250)], [0.020, 0.005], COPPER, "", 10)
    else:
        m.tube([(0, 0, -0.079), (0, 0, -0.083)], 0.028, shade(BRASS, -0.75), "", 10)
    return m


def ammo_crate():
    """Long side along x, standing on y = 0, 0.72 x 0.34 x 0.38 m."""
    m = Model({})
    for i in range(3):
        y = 0.065 + i * 0.090
        for z in (-0.165, 0.165):
            m.box((0, y, z), (0.700, 0.084, 0.024), shade(CRATE, (0.05, -0.06, 0.02)[i]), "")
        for x in (-0.338, 0.338):
            m.box((x, y, 0), (0.024, 0.084, 0.320), shade(CRATE, (-0.04, 0.05, -0.02)[i]), "")
    m.box((0, 0.155, 0), (0.660, 0.250, 0.310), shade(CRATE, -0.45), "")
    for i in range(4):
        m.box((0, 0.305, -0.135 + i * 0.090), (0.715, 0.026, 0.084), shade(CRATE, (0.08, -0.03, 0.05, -0.05)[i]), "")
    for x in (-0.215, 0.215):
        m.box((x, 0.327, 0), (0.070, 0.022, 0.375), shade(CRATE, -0.08), "")
        for z in (-0.186, 0.186):
            m.box((x, 0.165, z), (0.070, 0.320, 0.020), shade(CRATE, -0.10), "")
        m.box((x * 0.55, 0.285, -0.182), (0.044, 0.070, 0.016), STEEL, "")
        m.box((x * 0.55, 0.268, -0.192), (0.026, 0.032, 0.012), GUNMETAL, "")
    for x in (-0.335, 0.335):
        for z in (-0.160, 0.160):
            for y in (0.055, 0.262):
                m.box((x, y, z), (0.060, 0.044, 0.048), GUNMETAL, "")
        out = 1 if x > 0 else -1
        m.tube([(x + 0.014 * out, 0.215, -0.075), (x + 0.036 * out, 0.150, -0.055), (x + 0.040 * out, 0.120, 0),
                (x + 0.036 * out, 0.150, 0.055), (x + 0.014 * out, 0.215, 0.075)], 0.013, ROPE, "", 6)
    return m


def main():
    for name, model in (("submachine_gun", submachine_gun()), ("machine_gun", machine_gun()),
                        ("gun_carriage", gun_carriage()), ("gun_barrel", gun_barrel()), ("shell", shell(True)),
                        ("shell_case", shell(False)), ("ammo_crate", ammo_crate())):
        write_glb(os.path.join(OUT, name + ".glb"), name, low_poly_faces(model))


if __name__ == "__main__":
    main()
