#!/usr/bin/env python3
"""Pictures of the interface -> assets/ui/*.png (do not edit those by hand).

Icons are cut out of the author's sheets (docs/references/ui_parts.jpg, ui_menu.jpg); what the sheets do not have
is drawn here in the same style. Round buttons are drawn too. Portraits and pictures of buildings come from the models
of the game: tools/ui/shoot_models.gd saves them raw, and "outline" gives them the dark line of the other pictures.

Usage: tools/ui/make_ui.py            icons and buttons
       tools/ui/make_ui.py outline <folder with raw pictures>
Needs: pillow, numpy, scipy.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageEnhance
from scipy import ndimage

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets/ui"
SIZE = 160
ICONS = {"card_make_ammo": "ammo", "card_make_smg": "smg", "card_make_grenades": "grenade", "card_make_launcher": "launcher", "card_make_mg": "mg", "card_make_mortar": "mortar",
         "card_fuel": "fuel"}
DARK = np.array([38, 38, 28], float)
CREAM_TOP, CREAM_LOW = (250, 240, 212), (222, 200, 152)

# the sheets were measured on a picture 2000 pixels wide
ROWS = [
    ("ui_parts", 595, 142, [(x, 162) for x in (61, 251, 442, 633, 824, 1015, 1205, 1396, 1587, 1777)],
     "crosshair rifle shovel hammer hand boot crate scrap bags wire"),
    ("ui_parts", 763, 142, [(x, 162) for x in (61, 251, 442, 633, 824, 1015, 1205, 1396, 1587, 1777)],
     "trench gun _ _ _ foreman_hut truck _ grab helmet"),
    ("ui_parts", 931, 141, [(x, 152) for x in (61, 237, 410, 582, 754, 926, 1098, 1270, 1442, 1614, 1787)],
     "tent whistle pause camera undo turn accept cancel remove medal gear"),
    ("ui_menu", 741, 134, [(141, 200), (365, 200)], "news plan"),
    ("ui_menu", 903, 136, [(141, 200), (365, 200)], "stopwatch door"),
]


def cut(sheet: np.ndarray, x: float, y: float, w: float, h: float) -> Image.Image:
    """The icon on a riveted plate, without the plate."""
    k = sheet.shape[1] / 2000
    inset = 13
    part = sheet[round((y + inset) * k):round((y + h - inset - 4) * k), round((x + inset) * k):round((x + w - inset) * k)].astype(float)
    # the paint of the plate goes from lighter to darker: a smooth surface through the pixels that look like paint
    height, width = part.shape[:2]
    middle = np.median(np.concatenate([part[:12].reshape(-1, 3), part[-12:].reshape(-1, 3), part[:, :10].reshape(-1, 3)]), axis=0)
    paint = np.abs(part - middle).max(axis=2) < 26
    yy, xx = np.mgrid[0:height, 0:width] / 100.0
    terms = np.stack([np.ones_like(xx), xx, yy, xx * yy, xx * xx, yy * yy], axis=-1)
    fit = np.linalg.lstsq(terms[paint], part[paint], rcond=None)[0]
    far = np.abs(part - terms @ fit).max(axis=2)
    solid = far > 34
    for cy in (27 - inset * k, height - 27 + (inset + 4) * k):  # the rivets
        for cx in (28 - inset * k, width - 28 + inset * k):
            solid &= np.hypot(xx * 100 - cx, yy * 100 - cy) > 13
    solid = ndimage.binary_opening(solid, iterations=1)
    marks, count = ndimage.label(solid, np.ones((3, 3)))
    keep = np.zeros_like(solid)
    for i in range(1, count + 1):
        ys, xs = np.nonzero(marks == i)
        if len(ys) < 60:
            continue
        cx, cy = xs.mean(), ys.mean()
        corner = min(cx, width - cx) < 0.17 * width and min(cy, height - cy) < 0.2 * height
        edge = xs.min() < 3 or ys.min() < 3 or xs.max() > width - 4 or ys.max() > height - 4
        if corner or (edge and len(ys) < 2500):
            continue
        keep |= marks == i
    # a smooth dark line around it; half-transparent pixels were mixed with the paint and belong to that line
    smooth = ndimage.gaussian_filter(keep.astype(float), 2.6) > .5
    alpha = np.clip(3.6 - ndimage.distance_transform_edt(~smooth), 0, 1)
    mixed = np.clip((far - 30) / 40, 0, 1) * keep
    rgb = part * mixed[..., None] + DARK * (1 - mixed[..., None])
    return fitted(Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA"))


def fitted(image: Image.Image, size: int = SIZE, margin: int = 3) -> Image.Image:
    image = image.crop(image.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox())
    room = size - 2 * margin
    k = room / max(image.size)
    image = image.resize((max(1, round(image.width * k)), max(1, round(image.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (size, size))
    out.paste(image, ((size - image.width) // 2, (size - image.height) // 2))
    return out


def stamped(paint, line: float = 0.045) -> Image.Image:
    """Cream shape with a dark line: paint(draw, s) fills it with 255 on a square of the side s."""
    s = SIZE * 4
    mask = Image.new("L", (s, s))
    paint(ImageDraw.Draw(mask), s)
    shape = np.asarray(mask) > 127
    room = ndimage.distance_transform_edt(~shape) < line * s
    shade = np.linspace(0, 1, s)[:, None, None]
    fill = np.array(CREAM_TOP) * (1 - shade) + np.array(CREAM_LOW) * shade
    rgb = np.where(shape[..., None], np.broadcast_to(fill, (s, s, 3)), DARK)
    return fitted(Image.fromarray(np.dstack([rgb, room * 255.0]).astype(np.uint8), "RGBA"))


def ring(d, s, x, y, outer, inner):
    d.ellipse([(x - outer) * s, (y - outer) * s, (x + outer) * s, (y + outer) * s], fill=255)
    if inner:
        d.ellipse([(x - inner) * s, (y - inner) * s, (x + inner) * s, (y + inner) * s], fill=0)


def wheel(d, s):
    ring(d, s, .5, .5, .40, .29)
    for a in (math.pi / 2, math.pi, 0):
        d.line([(.5 * s, .5 * s), ((.5 + .33 * math.cos(a)) * s, (.5 + .33 * math.sin(a)) * s)], fill=255, width=int(.11 * s))
    ring(d, s, .5, .5, .13, 0)


def sleep(d, s):
    for x, y, k in ((.08, .42, .46), (.56, .12, .32)):
        t = .28 * k
        d.polygon([(px * s, py * s) for px, py in [(x, y), (x + k, y), (x + k, y + t), (x + .42 * k, y + k - t), (x + k, y + k - t), (x + k, y + k),
                                                    (x, y + k), (x, y + k - t), (x + .58 * k, y + t), (x, y + t)]], fill=255)


def people(d, s):
    for x, y, k in ((.24, .40, .8), (.76, .40, .8), (.5, .34, 1.0)):
        d.ellipse([(x - .17 * k) * s, (y - .17 * k) * s, (x + .17 * k) * s, (y + .17 * k) * s], fill=0 if x != .5 else 0)
    for x, y, k in ((.22, .40, .8), (.78, .40, .8)):
        ring(d, s, x, y, .12 * k, 0)
        d.pieslice([(x - .2 * k) * s, (y + .16 * k) * s, (x + .2 * k) * s, (y + .72 * k) * s], 180, 360, fill=255)
    d.pieslice([.23 * s, .47 * s, .77 * s, 1.15 * s], 180, 360, fill=0)
    d.ellipse([.31 * s, .13 * s, .69 * s, .51 * s], fill=0)
    ring(d, s, .5, .32, .14, 0)
    d.pieslice([.28 * s, .52 * s, .72 * s, 1.10 * s], 180, 360, fill=255)
    d.rectangle([0, .80 * s, s, s], fill=0)


def arrow(d, s):
    d.polygon([(x * s, y * s) for x, y in [(.08, .37), (.5, .37), (.5, .17), (.92, .5), (.5, .83), (.5, .63), (.08, .63)]], fill=255)


def play(d, s):
    d.polygon([(.24 * s, .12 * s), (.88 * s, .5 * s), (.24 * s, .88 * s)], fill=255)


def download(d, s):
    d.polygon([(x * s, y * s) for x, y in [(.39, .06), (.61, .06), (.61, .36), (.80, .36), (.5, .70), (.2, .36), (.39, .36)]], fill=255)
    d.polygon([(x * s, y * s) for x, y in [(.08, .66), (.2, .66), (.2, .82), (.8, .82), (.8, .66), (.92, .66), (.92, .94), (.08, .94)]], fill=255)


def tank(d, s):
    d.rounded_rectangle([.06 * s, .58 * s, .94 * s, .82 * s], .12 * s, fill=255)
    d.polygon([(x * s, y * s) for x, y in [(.12, .55), (.18, .44), (.84, .44), (.92, .55)]], fill=255)
    d.polygon([(x * s, y * s) for x, y in [(.34, .42), (.38, .26), (.64, .26), (.72, .42)]], fill=255)
    d.line([(.4 * s, .33 * s), (.02 * s, .30 * s)], fill=255, width=int(.055 * s))
    for x in (.2, .4, .6, .8):
        ring(d, s, x, .70, .06, 0)
        d.ellipse([(x - .055) * s, (.70 - .055) * s, (x + .055) * s, (.70 + .055) * s], fill=0)


def shield(d, s):
    d.polygon([(x * s, y * s) for x, y in [(.5, .03), (.90, .14), (.90, .56), (.5, .97), (.10, .56), (.10, .14)]], fill=255)


def bridge(d, s):
    d.pieslice([.04 * s, .20 * s, .96 * s, 1.12 * s], 180, 360, fill=255)
    d.pieslice([.15 * s, .34 * s, .85 * s, 1.04 * s], 180, 360, fill=0)
    for x in (.29, .5, .71):
        d.rectangle([(x - .035) * s, .30 * s, (x + .035) * s, .62 * s], fill=255)
    d.rectangle([0, .60 * s, s, .72 * s], fill=255)
    d.rectangle([.10 * s, .72 * s, .20 * s, .90 * s], fill=255)
    d.rectangle([.80 * s, .72 * s, .90 * s, .90 * s], fill=255)
    d.rectangle([.20 * s, .72 * s, .80 * s, s], fill=0)
    d.rectangle([0, .90 * s, s, s], fill=0)


def boat(d, s):
    """A landing craft from the side: high square bow, cabin at the stern."""
    d.polygon([(x * s, y * s) for x, y in [(.03, .22), (.13, .22), (.25, .42), (.62, .42), (.62, .16), (.86, .16), (.86, .42), (.97, .42), (.90, .66), (.22, .66)]], fill=255)
    d.rectangle([.68 * s, .23 * s, .80 * s, .33 * s], fill=0)
    wave = [(i / 60, .83 + .055 * math.sin(i / 60 * math.tau * 2.5)) for i in range(3, 58)]
    d.line([(x * s, y * s) for x, y in wave], fill=255, width=int(.10 * s), joint="curve")


def button(name: str, top, low, ring_top=(250, 240, 214), ring_low=(214, 200, 164)) -> None:
    """A round button of 256 pixels, and the same pressed."""
    for pressed in (False, True):
        s = 1024
        yy, xx = np.mgrid[0:s, 0:s]
        far = np.hypot(xx - s / 2 + .5, yy - s / 2 + .5) / (s / 2)
        k = np.clip((yy / s - .1) / .8, 0, 1)[..., None]
        face = np.array(top, float) * (1 - k) + np.array(low, float) * k
        if pressed:
            face = (np.array(low, float) * (1 - k) + np.array(top, float) * k) * .86
        rim = np.array(ring_top, float) * (1 - k) + np.array(ring_low, float) * k
        rgb = np.broadcast_to(DARK, (s, s, 3)).copy()
        rgb = np.where((far < .955)[..., None], rim, rgb)
        rgb = np.where((far < .845)[..., None], DARK, rgb)
        rgb = np.where((far < .80)[..., None], face * .80, rgb)
        up = np.hypot(xx - s / 2, yy - s / 2 + (-14 if pressed else 16)) / (s / 2)
        rgb = np.where(((up < .765) & (far < .80))[..., None], face, rgb)
        shine = (far < .73) & (np.hypot(xx - s / 2, yy - s / 2 - 34) / (s / 2) > .745) & (yy < s / 2)
        if not pressed:
            rgb = np.where(shine[..., None], face * .62 + 255 * .38, rgb)
        image = Image.fromarray(np.dstack([rgb, (far < .995) * 255.0]).astype(np.uint8), "RGBA")
        image.resize((256, 256), Image.LANCZOS).save(OUT / f"round_{name}{'_down' if pressed else ''}.png", optimize=True)


def rivet() -> None:
    """Grey, to be tinted with the paint of the plate."""
    s = 256
    yy, xx = np.mgrid[0:s, 0:s]
    far = np.hypot(xx - 127.5, yy - 127.5) / 128
    light = np.clip(215 - (xx + yy - s) / s * 90, 0, 255)
    grey = np.where(far < .72, light, 40)[..., None].repeat(3, axis=2)
    Image.fromarray(np.dstack([grey, (far < .98) * 255.0]).astype(np.uint8), "RGBA").resize((32, 32), Image.LANCZOS).save(OUT / "rivet.png")


def outlined(image: Image.Image, line: int = 7) -> Image.Image:
    """The dark line around a picture of a model."""
    wide = Image.new("RGBA", (image.width + 4 * line, image.height + 4 * line))
    wide.paste(image, (2 * line, 2 * line))
    a = np.asarray(wide).astype(float)
    alpha = a[..., 3:] / 255
    far = ndimage.distance_transform_edt(alpha[..., 0] < .5)
    edge = np.clip(line + .5 - far, 0, 1)[..., None]
    rgb = a[..., :3] * alpha + DARK * (1 - alpha)
    return Image.fromarray(np.dstack([rgb, np.maximum(alpha, edge) * 255]).astype(np.uint8), "RGBA")


def outline(folder: Path) -> None:
    for raw in sorted(folder.glob("*.png")):
        image = Image.open(raw).convert("RGBA")
        image = image.crop(image.getchannel("A").point(lambda a: 255 if a > 40 else 0).getbbox())
        if raw.stem.startswith("face_"):
            image = image.resize((round(image.width * 210 / image.height), 210), Image.LANCZOS)
            image = outlined(ImageEnhance.Brightness(image).enhance(1.22), 6)  # small and in a frame it looks darker
            image = image.crop((0, 0, image.width, image.height - 18))  # the shoulders end at the frame
        else:
            k = min(270 / image.width, 190 / image.height)
            icon = ICONS.get(raw.stem)
            if icon:  # the same picture serves as a square icon, too; long guns lie aslant
                turned = image.rotate(0 if icon in ("ammo", "grenade", "fuel") else 28, Image.BICUBIC, expand=True)
                turned = turned.crop(turned.getchannel("A").getbbox())
                n = 138 / max(turned.size)
                turned = outlined(turned.resize((round(turned.width * n), round(turned.height * n)), Image.LANCZOS), 5)
                square = Image.new("RGBA", (SIZE, SIZE))
                square.paste(turned, ((SIZE - turned.width) // 2, (SIZE - turned.height) // 2))
                square.save(OUT / f"{icon}.png", optimize=True)
                if icon == "fuel":
                    continue  # it has no card
            image = outlined(image.resize((round(image.width * k), round(image.height * k)), Image.LANCZOS), 5)
        image.save(OUT / raw.name, optimize=True)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    if len(sys.argv) > 2 and sys.argv[1] == "outline":
        outline(Path(sys.argv[2]))
        return
    sheets = {name: np.asarray(Image.open(ROOT / f"docs/references/{name}.jpg").convert("RGB")) for name in ("ui_parts", "ui_menu")}
    for sheet, y, h, cells, names in ROWS:
        for (x, w), name in zip(cells, names.split()):
            if name != "_":  # better pictures come from the models
                cut(sheets[sheet], x, y, w, h).save(OUT / f"{name}.png", optimize=True)
    for paint in (wheel, sleep, people, arrow, play, download, tank, shield, bridge, boat):
        stamped(paint).save(OUT / f"{paint.__name__}.png", optimize=True)
    rivet()
    button("red", (250, 104, 66), (206, 52, 32))
    button("gold", (255, 205, 84), (226, 152, 26))
    button("blue", (72, 178, 208), (28, 120, 160))
    button("brown", (178, 132, 92), (132, 88, 56))
    button("green", (126, 178, 78), (74, 126, 46))
    button("olive", (98, 104, 72), (66, 72, 48))
    button("grey", (122, 120, 108), (86, 84, 76), (180, 176, 160), (150, 146, 130))


if __name__ == "__main__":
    main()
