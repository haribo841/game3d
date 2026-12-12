#!/usr/bin/env python3
"""Builds every pixel texture of Game3D. You do not need to run this:
the finished PNG files are already in art/textures/.

Run it again only if you change the concept art or the drawing code:
    python tools/make_textures.py        (needs Python 3 with numpy and Pillow)

What it makes
  art/textures/fighter_albedo.png  one sheet ("atlas") with every body, gear,
                                   weapon, prop and wound texture
  art/textures/fighter_mask.png    for every pixel of the atlas: which colour
                                   group tints it (skin, hair, cloth...), so one
                                   texture gives many different-looking soldiers
  art/textures/arena_*.png         tiling textures for the arena walls and floor
  art/textures/blood_splat.png     a blood pool for the floor
  art/textures/field_*.png         the Step 3 battlefield (grass, earth, rock,
                                   trees, hills, and the grass/earth blend map)
  data/atlas_layout.gd             where each tile sits on the sheet (the game
                                   reads this; it is rewritten every run)

The face, tunic, trousers, boots, skin and hatchet head are cut straight out
of art/concept_levy.jpg. Everything else is drawn here in the same style.
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
TEX = ROOT / "art" / "textures"
CONCEPT = ROOT / "art" / "concept_levy.jpg"
LAYOUT_GD = ROOT / "data" / "atlas_layout.gd"

GROUPS = ["none", "skin", "hair", "cloth", "cloth2", "leather", "metal", "wood"]
G = {name: i for i, name in enumerate(GROUPS)}
MASK_STEP = 32          # mask value = group index * 32 (read back in the shader)

rng = np.random.default_rng(20261209)
_concept = Image.open(CONCEPT).convert("RGB")


# ===================================================================== helpers

def crop(box, size):
    """Cut a box out of the concept art and shrink it to `size` (w, h)."""
    return np.asarray(_concept.crop(box).resize(size, Image.BOX)).astype(float) / 255.0


def mirror_crop(box, size):
    """Like crop(), but mirrors the left half so the result is symmetric."""
    x0, y0, x1, y1 = box
    half = np.asarray(_concept.crop((x0, y0, x1, y1))).astype(float) / 255.0
    full = np.concatenate([half, half[:, ::-1]], axis=1)
    im = Image.fromarray((full * 255).astype(np.uint8)).resize(size, Image.BOX)
    return np.asarray(im).astype(float) / 255.0


def noise(h, w, cy, cx):
    """Smooth value noise that wraps around (tiles seamlessly), 0..1."""
    g = rng.random((cy, cx))
    ys = np.arange(h) * cy / h
    xs = np.arange(w) * cx / w
    y0 = np.floor(ys).astype(int)
    x0 = np.floor(xs).astype(int)
    fy = ys - y0
    fx = xs - x0
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    y1 = (y0 + 1) % cy
    x1 = (x0 + 1) % cx
    a = g[y0][:, x0]
    b = g[y0][:, x1]
    c = g[y1][:, x0]
    d = g[y1][:, x1]
    top = a * (1 - fx) + b * fx
    bot = c * (1 - fx) + d * fx
    return top * (1 - fy)[:, None] + bot * fy[:, None]


def fbm(h, w, base=2, octaves=3):
    total = np.zeros((h, w))
    amp = 1.0
    norm = 0.0
    for i in range(octaves):
        c = base * (2 ** i)
        total += amp * noise(h, w, min(c, h), min(c, w))
        norm += amp
        amp *= 0.5
    return total / norm


def speckle(h, w, amount):
    return (rng.random((h, w)) - 0.5) * 2 * amount


def gray(v):
    """Grey detail image from a 2D array."""
    return np.repeat(np.clip(v, 0, 1)[:, :, None], 3, axis=2)


def lum(rgb):
    return rgb[..., 0] * 0.3 + rgb[..., 1] * 0.59 + rgb[..., 2] * 0.11


def posterize(rgb, levels=24):
    return np.round(np.clip(rgb, 0, 1) * levels) / levels


class Tile:
    def __init__(self, name, w, h, group="none"):
        self.name = name
        self.w = w
        self.h = h
        self.rgb = np.zeros((h, w, 3))
        self.grp = np.full((h, w), G[group], dtype=int)

    def set(self, rgb, group=None, where=None):
        if where is None:
            where = np.ones((self.h, self.w), dtype=bool)
        self.rgb[where] = rgb[where] if rgb.ndim == 3 else rgb
        if group is not None:
            self.grp[where] = G[group]
        return self

    def copy(self, name):
        t = Tile(name, self.w, self.h)
        t.rgb = self.rgb.copy()
        t.grp = self.grp.copy()
        return t


TILES = []


def add(tile):
    TILES.append(tile)
    return tile


def yy(h, w):
    return np.mgrid[0:h, 0:w]


# =========================================================== colour defaults
# Tints that reproduce the concept art. Detail textures are stored divided by
# these, so tint x detail gives back the concept colours; other tints (blond
# hair, blue cloth...) change the look without new textures.

def ref_color(rgb, pct=97):
    flat = rgb.reshape(-1, 3)
    return np.clip(np.percentile(flat, pct, axis=0), 0.05, 1.0)


FACE = mirror_crop((563, 116, 593, 246), (32, 40))
TUNIC_FRONT = crop((568, 256, 682, 370), (32, 32))
TUNIC_PLAIN = crop((574, 380, 684, 490), (32, 32))
TUNIC_PLAIN2 = crop((560, 300, 640, 380), (32, 32))
TROUSERS = crop((551, 566, 591, 700), (16, 32))
BOOT = crop((528, 728, 612, 790), (16, 16))
SKIN_ARM = crop((749, 404, 791, 468), (16, 32))
AXE_HEAD = crop((316, 362, 412, 492), (32, 32))
HAIR_SRC = crop((560, 72, 640, 122), (32, 20))

_face_lum = lum(FACE)
_fy, _fx = yy(40, 32)
FACE_HAIR = (_face_lum < 0.36) & (_fy < 12)
SKIN_PIX = np.concatenate([FACE[~FACE_HAIR].reshape(-1, 3), SKIN_ARM.reshape(-1, 3)])
TINTS = {
    "skin": ref_color(SKIN_PIX, 96),
    "hair": ref_color(HAIR_SRC, 96),
    "cloth": ref_color(np.concatenate([TUNIC_PLAIN, TUNIC_PLAIN2]), 96),
    "cloth2": ref_color(TROUSERS, 96),
    "leather": ref_color(BOOT, 96),
    "metal": np.array([0.82, 0.84, 0.88]),
    "wood": np.array([0.55, 0.40, 0.26]),
}


def detail(rgb, group):
    return np.clip(rgb / TINTS[group], 0, 1)


# ============================================================ material looks
# All of these return "detail" images (0..1) for a tinted group.

def hair_detail(h, w):
    base = 0.62 + 0.22 * fbm(h, w, 2, 3)
    streak = np.zeros((h, w))
    for _ in range(w * 2):
        x = rng.integers(0, w)
        y = rng.integers(0, h)
        ln = rng.integers(2, 6)
        streak[y:y + ln, x] -= rng.uniform(0.08, 0.2)
    patches = (fbm(h, w, 4, 2) > 0.62) * 0.18
    return gray(base + streak + patches + speckle(h, w, 0.04))


def skin_detail(h, w):
    return gray(0.9 + 0.06 * fbm(h, w, 2, 2) + speckle(h, w, 0.025))


def cloth_detail(h, w, src=None):
    if src is not None:
        return detail(src, "cloth")
    return gray(0.75 + 0.18 * fbm(h, w, 3, 3) + speckle(h, w, 0.05))


def quilted(h, w):
    """Gambeson: padded diamonds with stitching."""
    y, x = yy(h, w)
    v = 0.82 + 0.08 * fbm(h, w, 3, 2)
    s = 8
    d1 = (x + y) % s
    d2 = (x - y) % s
    stitch = (d1 == 0) | (d2 == 0)
    puff = 0.07 * (np.minimum(np.minimum(d1, s - d1), np.minimum(d2, s - d2)) / (s / 2))
    v = v + puff - stitch * 0.25
    return gray(v + speckle(h, w, 0.03))


def leather_detail(h, w):
    v = 0.72 + 0.2 * fbm(h, w, 3, 3) + speckle(h, w, 0.05)
    scratches = rng.random((h, w)) > 0.97
    v[scratches] -= 0.18
    return gray(v)


def mail_detail(h, w):
    """Rows of little rings."""
    y, x = yy(h, w)
    row = y // 2
    offs = (row % 2) * 2
    ring = ((x + offs) % 4)
    v = np.where(ring == 0, 0.35, np.where(ring == 2, 0.55, 0.85))
    v = np.where(y % 2 == 1, v * 0.82, v)
    v = v + 0.1 * fbm(h, w, 2, 2) + speckle(h, w, 0.05)
    return gray(v)


def plate_detail(h, w, ridge=True, rivets=True):
    y, x = yy(h, w)
    v = 0.62 + 0.22 * (1 - np.abs(x / (w - 1) - 0.42) * 1.6)
    v = v + 0.06 * fbm(h, w, 2, 2) + speckle(h, w, 0.02)
    if ridge:
        cx = w // 2
        v[:, cx] += 0.22
        v[:, cx - 1] -= 0.1
    edge = (x == 0) | (x == w - 1) | (y == 0) | (y == h - 1)
    v[edge] -= 0.22
    if rivets:
        for ry in (2, h - 3):
            for rx in range(2, w - 1, 6):
                v[ry, rx] = 1.0
                if rx + 1 < w:
                    v[ry, rx + 1] = 0.45
    return gray(v)


def metal_plain(h, w, base=0.7):
    return gray(base + 0.12 * fbm(h, w, 2, 2) + speckle(h, w, 0.04))


def wood_detail(h, w, along="y"):
    """Wood grain. along = direction of the grain lines."""
    y, x = yy(h, w)
    n = fbm(h, w, 2, 3)
    if along == "y":
        g = np.sin((x + n * 6) * 2.2) * 0.5 + 0.5
    else:
        g = np.sin((y + n * 6) * 2.2) * 0.5 + 0.5
    v = 0.68 + 0.16 * g + 0.1 * n + speckle(h, w, 0.04)
    knots = rng.random((h, w)) > 0.995
    v[knots] -= 0.3
    return gray(v)


def wood_end(h, w):
    y, x = yy(h, w)
    r = np.sqrt((x - w / 2 + 0.5) ** 2 + (y - h / 2 + 0.5) ** 2)
    v = 0.78 + 0.12 * np.sin(r * 1.7 + fbm(h, w, 2, 2) * 3) + speckle(h, w, 0.03)
    return gray(v)


# ============================================================== head tiles

def face_with_beard(t):
    y, x = yy(t.h, t.w)
    beard = ((y >= 27) | ((y >= 17) & ((x <= 3) | (x >= t.w - 4)))) & (y <= 38)
    beard &= ~((y >= 29) & (y <= 30) & (x >= 11) & (x <= 20))     # keep the mouth
    t.set(hair_detail(t.h, t.w) * 0.85, "hair", beard)
    return t


def head_tiles():
    # Plain face straight from the concept art.
    face = Tile("face_plain", 32, 40)
    face.set(detail(FACE, "skin"), "skin")
    face.set(detail(FACE, "hair"), "hair", FACE_HAIR)
    add(face)
    add(face_with_beard(face.copy("face_beard")))

    y, x = yy(40, 32)

    def helm_over(src, name):
        t = src.copy(name)
        cap = y < 14
        t.set(plate_detail(40, 32, ridge=True, rivets=False), "metal", cap)
        rim = (y >= 12) & (y < 14)
        t.set(gray(np.full((40, 32), 0.55)), "metal", rim)
        nasal = (x >= 14) & (x <= 17) & (y >= 12) & (y < 26)
        t.set(gray(np.full((40, 32), 0.9) - (x == 17) * 0.3), "metal", nasal)
        return t

    def coif_over(src, name):
        t = src.copy(name)
        ring = (y < 10) | (x < 5) | (x >= 27) | (y >= 34)
        t.set(mail_detail(40, 32), "metal", ring)
        return t

    def cap_over(src, name):
        t = src.copy(name)
        cap = y < 11
        t.set(leather_detail(40, 32), "leather", cap)
        t.set(gray(np.full((40, 32), 0.5)), "leather", (y >= 9) & (y < 11))
        stitch = cap & (x == 15) & (y % 2 == 0)
        t.set(gray(np.full((40, 32), 0.35)), "leather", stitch)
        return t

    beard = TILES[-1]
    add(helm_over(face, "face_helm"))
    add(helm_over(beard, "face_helm_beard"))
    add(coif_over(face, "face_coif"))
    add(coif_over(beard, "face_coif_beard"))
    add(cap_over(face, "face_cap"))
    add(cap_over(beard, "face_cap_beard"))

    great = Tile("face_great", 32, 40)
    great.set(plate_detail(40, 32, ridge=True, rivets=True), "metal")
    slit = ((y == 14) | (y == 15)) & (x >= 4) & (x <= 27) & (np.abs(x - 15.5) > 1.2)
    great.set(gray(np.full((40, 32), 0.08)), "metal", slit)
    holes = (y >= 24) & (y <= 32) & (y % 3 == 0) & (x >= 19) & (x <= 26) & (x % 3 == 0)
    great.set(gray(np.full((40, 32), 0.1)), "metal", holes)
    add(great)

    # Sides: the face is towards the RIGHT edge of the tile.
    jag = (fbm(1, 32, 4, 1)[0] * 6).astype(int)

    def side_plain(name):
        t = Tile(name, 32, 40)
        t.set(skin_detail(40, 32), "skin")
        hair = (y < 15 + jag[x] // 2) | ((x < 13) & (y < 33 + jag[x] // 3))
        t.set(hair_detail(40, 32), "hair", hair)
        ear = ((x - 18) ** 2 / 9 + (y - 21) ** 2 / 16) <= 1
        t.set(gray(np.full((40, 32), 0.72) + ((x - 18) ** 2 < 2) * 0.1), "skin", ear & ~hair)
        return t

    add(side_plain("side_plain"))
    t = side_plain("side_helm")
    t.set(plate_detail(40, 32, ridge=False, rivets=False), "metal", y < 17)
    t.set(gray(np.full((40, 32), 0.55)), "metal", (y >= 15) & (y < 17))
    add(t)
    add(Tile("side_coif", 32, 40).set(mail_detail(40, 32), "metal"))
    t = side_plain("side_cap")
    t.set(leather_detail(40, 32), "leather", y < 12)
    t.set(gray(np.full((40, 32), 0.5)), "leather", (y >= 10) & (y < 12))
    add(t)
    t = Tile("side_great", 32, 40).set(plate_detail(40, 32, ridge=False, rivets=True), "metal")
    add(t)

    def back_plain(name):
        t = Tile(name, 32, 40)
        t.set(skin_detail(40, 32), "skin")
        t.set(hair_detail(40, 32), "hair", y < 33 + jag[x] // 3)
        return t

    add(back_plain("back_plain"))
    t = back_plain("back_helm")
    t.set(plate_detail(40, 32, ridge=True, rivets=False), "metal", y < 17)
    t.set(gray(np.full((40, 32), 0.55)), "metal", (y >= 15) & (y < 17))
    add(t)
    add(Tile("back_coif", 32, 40).set(mail_detail(40, 32), "metal"))
    t = back_plain("back_cap")
    t.set(leather_detail(40, 32), "leather", y < 12)
    t.set(gray(np.full((40, 32), 0.5)), "leather", (y >= 10) & (y < 12))
    add(t)
    add(Tile("back_great", 32, 40).set(plate_detail(40, 32, ridge=True, rivets=True), "metal"))

    y2, x2 = yy(32, 32)
    top = Tile("top_plain", 32, 32).set(hair_detail(32, 32), "hair")
    add(top)
    t = Tile("top_helm", 32, 32).set(metal_plain(32, 32, 0.74), "metal")
    t.set(gray(np.full((32, 32), 0.95)), "metal", (np.abs(x2 - 15.5) < 1) | (np.abs(y2 - 15.5) < 1))
    add(t)
    add(Tile("top_coif", 32, 32).set(mail_detail(32, 32), "metal"))
    t = Tile("top_cap", 32, 32).set(leather_detail(32, 32), "leather")
    t.set(gray(np.full((32, 32), 0.4)), "leather", ((x2 == 15) | (y2 == 15)) & ((x2 + y2) % 2 == 0))
    add(t)
    add(Tile("top_great", 32, 32).set(plate_detail(32, 32, ridge=True, rivets=True), "metal"))


# ============================================================== body tiles

def body_tiles():
    y, x = yy(32, 32)
    # Tunic, straight from the concept. The front shows the V neck and lacing.
    tf = Tile("tunic_front", 32, 32)
    tf.set(detail(TUNIC_FRONT, "cloth"), "cloth")
    l = lum(TUNIC_FRONT)
    skin = (l > 0.5) & (TUNIC_FRONT[..., 0] > TUNIC_FRONT[..., 2] + 0.12) & (y < 12)
    tf.set(detail(TUNIC_FRONT, "skin"), "skin", skin)
    add(tf)
    add(Tile("tunic_back", 32, 32).set(detail(TUNIC_PLAIN, "cloth"), "cloth"))
    add(Tile("tunic_side", 32, 32).set(detail(TUNIC_PLAIN2, "cloth"), "cloth"))

    belt = (y >= 1) & (y <= 4)
    t = Tile("tunic_lower", 32, 32).set(detail(TUNIC_PLAIN, "cloth"), "cloth")
    t.set(leather_detail(32, 32) * 0.8, "leather", belt)
    t.set(gray(np.full((32, 32), 0.9)), "metal", belt & (x >= 14) & (x <= 17))
    add(t)

    neck_hole = ((x - 15.5) ** 2 / 30 + (y + 1) ** 2 / 16) <= 1
    for name, fn, group in (("gambeson", quilted, "cloth"), ("jerkin", leather_detail, "leather"),
                            ("mail", mail_detail, "metal")):
        front = Tile(name + "_front", 32, 32).set(fn(32, 32), group)
        front.set(skin_detail(32, 32), "skin", neck_hole)
        if name == "jerkin":
            laces = (np.abs(x - 15.5) < 0.6) | ((np.abs(x - 15.5) < 2.6) & (y % 4 == 0) & (y > 4))
            front.set(gray(np.full((32, 32), 0.35)), "leather", laces & (y < 24))
        if name == "gambeson":
            front.set(gray(np.full((32, 32), 0.6)), "cloth", (x == 15) | (x == 16))
        add(front)
        add(Tile(name + "_back", 32, 32).set(fn(32, 32), group))
        add(Tile(name + "_side", 32, 32).set(fn(32, 32), group))
        lower = Tile(name + "_lower", 32, 32).set(fn(32, 32), group)
        lower.set(leather_detail(32, 32) * 0.8, "leather", belt)
        add(lower)

    pf = Tile("plate_front", 32, 32).set(plate_detail(32, 32, ridge=True, rivets=True), "metal")
    pf.set(skin_detail(32, 32), "skin", neck_hole)
    add(pf)
    add(Tile("plate_back", 32, 32).set(plate_detail(32, 32, ridge=True, rivets=True), "metal"))
    add(Tile("plate_side", 32, 32).set(plate_detail(32, 32, ridge=False, rivets=True), "metal"))
    pl = Tile("plate_lower", 32, 32).set(mail_detail(32, 32), "metal")
    for band in range(4):
        rows = (y >= band * 6) & (y < band * 6 + 5)
        pl.set(plate_detail(32, 32, ridge=False, rivets=False) - (y == band * 6 + 4)[..., None] * 0.2,
               "metal", rows)
    add(pl)

    # Limbs (narrow tiles, top of the tile = towards the body).
    y, x = yy(32, 16)
    t = Tile("sleeve_tunic", 16, 32).set(detail(SKIN_ARM, "skin"), "skin")
    t.set(detail(TUNIC_PLAIN[:, :16], "cloth"), "cloth", y < 17)
    t.set(detail(TUNIC_PLAIN[:, :16], "cloth") * 0.7, "cloth", (y >= 15) & (y < 17))
    add(t)
    add(Tile("sleeve_gambeson", 16, 32).set(quilted(32, 16), "cloth"))
    t = Tile("sleeve_jerkin", 16, 32).set(detail(SKIN_ARM, "skin"), "skin")
    t.set(leather_detail(32, 16), "leather", y < 14)
    add(t)
    add(Tile("sleeve_mail", 16, 32).set(mail_detail(32, 16), "metal"))
    add(Tile("forearm_skin", 16, 32).set(detail(SKIN_ARM, "skin"), "skin"))
    t = Tile("forearm_bracer", 16, 32).set(detail(SKIN_ARM, "skin"), "skin")
    t.set(leather_detail(32, 16), "leather", y >= 10)
    t.set(gray(np.full((32, 16), 0.4)), "leather", (y >= 10) & (y % 5 == 0))
    add(t)
    add(Tile("forearm_vambrace", 16, 32).set(plate_detail(32, 16, ridge=True, rivets=True), "metal"))
    add(Tile("leg_trousers", 16, 32).set(detail(TROUSERS, "cloth2"), "cloth2"))
    add(Tile("leg_mail", 16, 32).set(mail_detail(32, 16), "metal"))
    t = Tile("shin_trousers", 16, 32).set(detail(TROUSERS[::-1], "cloth2"), "cloth2")
    add(t)
    add(Tile("shin_mail", 16, 32).set(mail_detail(32, 16), "metal"))
    add(Tile("shin_greave", 16, 32).set(plate_detail(32, 16, ridge=True, rivets=True), "metal"))

    y, x = yy(16, 16)
    t = Tile("hand_skin", 16, 16).set(detail(SKIN_ARM[8:24], "skin"), "skin")
    t.set(gray(np.full((16, 16), 0.7)), "skin", (y == 11) & (x % 4 != 3))
    add(t)
    t = Tile("hand_gauntlet", 16, 16).set(metal_plain(16, 16, 0.72), "metal")
    t.set(gray(np.full((16, 16), 0.4)), "metal", (y % 4 == 3))
    add(t)
    add(Tile("boot", 16, 16).set(detail(BOOT, "leather"), "leather"))
    add(Tile("boot_sole", 16, 16).set(leather_detail(16, 16) * 0.45, "leather"))
    add(Tile("foot_bare", 16, 16).set(skin_detail(16, 16) * 0.92, "skin"))
    add(Tile("neck_skin", 16, 16).set(skin_detail(16, 16) * 0.88, "skin"))
    add(Tile("neck_mail", 16, 16).set(mail_detail(16, 16), "metal"))
    add(Tile("skin", 16, 16).set(skin_detail(16, 16), "skin"))


# ============================================================ weapons, gear

def gear_tiles():
    y, x = yy(32, 16)
    v = 0.78 + 0.1 * fbm(32, 16, 2, 2)
    v[:, 7:9] -= 0.18                          # fuller down the middle
    v[:, 0] = 1.0
    v[:, 15] = 1.0                             # bright sharpened edges
    v[:, 1] = 0.92
    v[:, 14] = 0.92
    add(Tile("blade", 16, 32).set(gray(v + speckle(32, 16, 0.02)), "metal"))
    add(Tile("metal_plain", 16, 16).set(metal_plain(16, 16, 0.75), "metal"))
    add(Tile("metal_dark", 16, 16).set(metal_plain(16, 16, 0.5), "metal"))
    t = Tile("axe_head", 32, 32).set(detail(AXE_HEAD, "metal"), "metal")
    add(t)
    add(Tile("wood_handle", 16, 32).set(wood_detail(32, 16, "y"), "wood"))
    add(Tile("wood_end", 16, 16).set(wood_end(16, 16), "wood"))
    y2, x2 = yy(16, 16)
    grip = 0.6 + 0.25 * (((x2 + y2) % 4) < 2) + speckle(16, 16, 0.04)
    add(Tile("grip", 16, 16).set(gray(grip), "leather"))

    # Shields: wooden planks, team paint, iron boss and rim.
    y, x = yy(32, 32)
    r = np.sqrt((x - 15.5) ** 2 + (y - 15.5) ** 2)
    planks = wood_detail(32, 32, "y")
    planks[(x % 8) == 0] *= 0.6
    face = Tile("shield_round", 32, 32).set(planks, "wood")
    paint = (r < 14) & ((np.abs(x - 15.5) < 4) | (np.abs(y - 15.5) < 4) | (r > 10.5))
    face.set(cloth_detail(32, 32) * 0.95, "cloth", paint)
    face.set(metal_plain(32, 32, 0.6), "metal", r >= 14.5)
    face.set(metal_plain(32, 32, 0.8) + (r < 2)[..., None] * 0.2, "metal", r < 4.5)
    add(face)
    back = Tile("shield_back", 32, 32).set(planks * 0.85, "wood")
    back.set(leather_detail(32, 32) * 0.7, "leather", (y >= 13) & (y <= 18) & (x > 4) & (x < 27))
    add(back)
    add(Tile("shield_rim", 16, 16).set(metal_plain(16, 16, 0.55), "metal"))
    y, x = yy(40, 32)
    kite = Tile("shield_kite", 32, 40).set(wood_detail(40, 32, "y"), "wood")
    stripe = (np.abs(x - 15.5) < 4) | ((y >= 10) & (y < 17))
    kite.set(cloth_detail(40, 32), "cloth", ~stripe)
    kite.set(gray(np.full((40, 32), 0.92)) * 0.75, "cloth", stripe)
    edge = (x < 2) | (x > 29) | (y < 2)
    kite.set(metal_plain(40, 32, 0.6), "metal", edge)
    add(kite)


# ========================================================= wounds and props
# Raw colours (group "none"), except the thin skin rim of each wound.

MUSCLE = np.array([0.55, 0.07, 0.06])
FAT = np.array([0.88, 0.76, 0.46])
BONE = np.array([0.92, 0.88, 0.76])
MARROW = np.array([0.45, 0.08, 0.07])
BRAIN = np.array([0.80, 0.55, 0.55])


def flesh_tile(name, kind):
    n = 32
    y, x = yy(n, n)
    dx = (x - 15.5) / 15.5
    dy = (y - 15.5) / 15.5
    sq = np.maximum(np.abs(dx), np.abs(dy))      # follows the boxy outline of a cut
    rd = np.sqrt(dx * dx + dy * dy)
    t = Tile(name, n, n)
    fibre = 0.85 + 0.25 * fbm(n, n, 4, 2) + speckle(n, n, 0.08)
    col = MUSCLE[None, None, :] * fibre[..., None]
    if kind == "limb":
        col = np.where((rd < 0.36)[..., None], BONE * (0.95 + speckle(n, n, 0.04))[..., None], col)
        col = np.where((rd < 0.16)[..., None], MARROW[None, None, :] * np.ones((n, n, 1)), col)
    elif kind == "torso":
        spine = np.sqrt((dx) ** 2 + (dy - 0.62) ** 2) < 0.2
        col = np.where(spine[..., None], BONE * np.ones((n, n, 1)), col)
        ribs = (sq > 0.66) & (sq < 0.76) & ((x + y) % 5 < 3)
        col = np.where(ribs[..., None], BONE * 0.9 * np.ones((n, n, 1)), col)
        organs = ((dx + 0.25) ** 2 + (dy + 0.15) ** 2 < 0.12) | ((dx - 0.3) ** 2 + (dy + 0.1) ** 2 < 0.1)
        col = np.where(organs[..., None], np.array([0.38, 0.05, 0.08]) * fibre[..., None], col)
    elif kind == "head":
        skull = sq > 0.72
        brain = BRAIN * (0.85 + 0.25 * (np.sin(x * 1.3 + fbm(n, n, 3, 2) * 6) > 0.3))[..., None]
        col = np.where(skull[..., None], BONE * np.ones((n, n, 1)), brain)
    t.set(col, "none")
    if kind != "head":
        t.set(np.ones((n, n, 3)) * FAT, "none", (sq > 0.8) & (sq <= 0.9))
    rim = sq > 0.9
    t.set(skin_detail(n, n), "skin", rim)
    return t


def prop_tiles():
    add(flesh_tile("cap_limb", "limb"))
    add(flesh_tile("cap_torso", "torso"))
    add(flesh_tile("cap_head", "head"))
    y, x = yy(16, 16)
    add(Tile("cap_metal", 16, 16).set(gray(0.95 + speckle(16, 16, 0.04) - ((x + y) % 7 == 0) * 0.1), "metal"))
    add(Tile("cap_wood", 16, 16).set(np.array([0.86, 0.72, 0.5]) * (0.95 + speckle(16, 16, 0.05))[..., None], "none"))
    straw_cut = np.array([0.85, 0.72, 0.36]) * (0.8 + 0.3 * rng.random((16, 16)))[..., None]
    add(Tile("cap_straw", 16, 16).set(straw_cut, "none"))

    y, x = yy(32, 32)
    crate = wood_detail(32, 32, "x")
    crate[(y % 8) == 0] *= 0.6
    frame = (x < 3) | (x > 28) | (y < 3) | (y > 28) | (np.abs(x - y) < 2)
    crate[frame] = wood_detail(32, 32, "y")[frame] * 0.8
    add(Tile("crate", 32, 32).set(crate, "wood"))
    staves = wood_detail(32, 32, "y")
    staves[(x % 6) == 0] *= 0.6
    barrel = Tile("barrel_side", 32, 32).set(staves, "wood")
    barrel.set(metal_plain(32, 32, 0.45), "metal", ((y >= 4) & (y <= 6)) | ((y >= 25) & (y <= 27)))
    add(barrel)
    r = np.sqrt((x - 15.5) ** 2 + (y - 15.5) ** 2)
    top = Tile("barrel_top", 32, 32).set(wood_detail(32, 32, "x"), "wood")
    top.set(metal_plain(32, 32, 0.45), "metal", r > 13.5)
    add(top)
    straw = np.array([0.80, 0.66, 0.32])[None, None, :] * (0.75 + 0.3 * rng.random((32, 32)))[..., None]
    for _ in range(60):
        sx, sy = rng.integers(0, 32, 2)
        straw[sy:sy + rng.integers(2, 5), sx] *= 0.7
    add(Tile("straw", 32, 32).set(straw, "none"))
    sack = np.array([0.62, 0.52, 0.36])[None, None, :] * (0.85 + 0.15 * (((x % 2) ^ (y % 2)) > 0)
                                                           + speckle(32, 32, 0.05))[..., None]
    add(Tile("sack", 32, 32).set(sack, "none"))


# ============================================================ arena textures

def arena_textures():
    s = 64
    y, x = yy(s, s)
    # Floor: big worn flagstones.
    base = np.array([0.36, 0.31, 0.26])
    n = fbm(s, s, 4, 3)
    col = base[None, None, :] * (0.8 + 0.4 * n + speckle(s, s, 0.06))[..., None]
    rows = [0, 20, 44]
    for i, r0 in enumerate(rows):
        r1 = rows[i + 1] if i + 1 < len(rows) else s
        col[r0] *= 0.45
        off = [0, 26, 11][i]
        for c0 in (off, off + 32):
            col[r0:r1, c0 % s] *= 0.45
        tint = 0.85 + 0.3 * rng.random()
        col[r0 + 1:r1] *= tint
    cracks = rng.random((s, s)) > 0.985
    col[cracks] *= 0.6
    save(col, "arena_floor.png")

    # Walls: dark bricks.
    col = np.array([0.42, 0.28, 0.2])[None, None, :] * (0.75 + 0.4 * fbm(s, s, 4, 3)
                                                        + speckle(s, s, 0.07))[..., None]
    mortar = (y % 16 == 0) | (((x + (y // 16) % 2 * 16) % 32) == 0)
    col[mortar] = np.array([0.16, 0.13, 0.11])
    for by in range(4):
        for bx in range(2):
            region = (y // 16 == by) & (((x + by % 2 * 16) // 32) % 2 == bx)
            col[region & ~mortar] *= 0.85 + 0.3 * rng.random()
    save(col, "arena_wall.png")

    # Trim: rusty iron band with rivets.
    col = np.array([0.38, 0.24, 0.16])[None, None, :] * (0.7 + 0.5 * fbm(s, s, 4, 3)
                                                         + speckle(s, s, 0.08))[..., None]
    col[(y % 32 == 0) | (y % 32 == 31)] *= 0.5
    rivet = (y % 32 == 16) & (x % 16 == 8)
    col[rivet] = np.array([0.72, 0.55, 0.4])
    save(col, "arena_trim.png")

    # Pillars: large stone blocks.
    col = np.array([0.44, 0.40, 0.34])[None, None, :] * (0.78 + 0.35 * fbm(s, s, 3, 3)
                                                         + speckle(s, s, 0.05))[..., None]
    col[(y % 32 == 0) | (x % 64 == 0)] *= 0.5
    save(col, "arena_pillar.png")

    # Dark wooden planks (gates, barricades).
    w = wood_detail(s, s, "y")[..., 0]
    col = np.array([0.36, 0.24, 0.14])[None, None, :] * (w * 1.1)[..., None]
    col[(x % 16) == 0] *= 0.5
    save(col, "arena_wood.png")

    # Blood pool with soft ragged edges (alpha).
    n = 32
    y, x = yy(n, n)
    r = np.sqrt((x - 15.5) ** 2 + (y - 15.5) ** 2) / 15.5
    edge = r + 0.35 * (fbm(n, n, 4, 2) - 0.5)
    alpha = (edge < 0.75).astype(float)
    blood = np.zeros((n, n, 4))
    blood[..., 0] = 0.38 + 0.12 * rng.random((n, n))
    blood[..., 1] = 0.02
    blood[..., 2] = 0.02
    blood[..., 3] = alpha
    Image.fromarray((blood * 255).astype(np.uint8), "RGBA").save(TEX / "blood_splat.png")


def save(col, name):
    Image.fromarray((posterize(col, 32) * 255).astype(np.uint8), "RGB").save(TEX / name)


# ================================================================= packing

def pack(tiles, width=512):
    order = sorted(tiles, key=lambda t: (-t.h, -t.w, t.name))
    x = y = shelf_h = 0
    place = {}
    for t in order:
        if x + t.w > width:
            x = 0
            y += shelf_h
            shelf_h = 0
        place[t.name] = (x, y)
        x += t.w
        shelf_h = max(shelf_h, t.h)
    height = y + shelf_h
    h2 = 1
    while h2 < height:
        h2 *= 2
    return place, h2


def write_atlas():
    place, height = pack(TILES)
    albedo = np.zeros((height, 512, 3))
    mask = np.zeros((height, 512, 3), dtype=np.uint8)
    albedo[...] = np.array([1.0, 0.0, 1.0])          # unused space: magenta, easy to spot
    for t in TILES:
        x, y = place[t.name]
        albedo[y:y + t.h, x:x + t.w] = posterize(t.rgb, 32)
        mask[y:y + t.h, x:x + t.w] = (t.grp * MASK_STEP)[..., None].astype(np.uint8)
    Image.fromarray((albedo * 255).round().astype(np.uint8), "RGB").save(TEX / "fighter_albedo.png")
    Image.fromarray(mask, "RGB").save(TEX / "fighter_mask.png")

    lines = [
        "class_name AtlasLayout",
        "extends RefCounted",
        "## Where every tile sits on art/textures/fighter_albedo.png (and fighter_mask.png).",
        "## GENERATED by tools/make_textures.py: run that script instead of editing this file.",
        "",
        "const SIZE := Vector2i(512, %d)" % height,
        "",
        "## Colour groups in fighter_mask.png (mask value = index * %d)." % MASK_STEP,
        "const GROUPS := [%s]" % ", ".join('"%s"' % g for g in GROUPS),
        "",
        "## Tints that give back the colours of the concept art.",
        "const CONCEPT_TINTS := {",
    ]
    for g in GROUPS[1:]:
        c = TINTS[g]
        lines.append('\t"%s": Color(%.3f, %.3f, %.3f),' % (g, c[0], c[1], c[2]))
    lines += ["}", "", "## name -> Rect2i(x, y, width, height) in pixels", "const TILES := {"]
    for t in sorted(TILES, key=lambda t: t.name):
        x, y = place[t.name]
        lines.append('\t"%s": Rect2i(%d, %d, %d, %d),' % (t.name, x, y, t.w, t.h))
    lines += ["}", ""]
    LAYOUT_GD.write_text("\n".join(lines))
    print("atlas 512 x %d, %d tiles" % (height, len(TILES)))
    for g in GROUPS[1:]:
        print("  tint %-8s %s" % (g, np.round(TINTS[g], 3)))


def field_textures():
    """Step 3 battlefield: grass, trampled earth, rock, bark, leaves, far hills.
    Runs last, so the textures above come out exactly as before."""
    s = 64
    y, x = yy(s, s)
    # Grass: muted olive with darker tufts and a few dry blades. Only fine
    # detail, so the 2 m tiles don't show (the ground shader adds big patches).
    n = fbm(s, s, 8, 3)
    col = np.array([0.33, 0.36, 0.17])[None, None, :] * (0.82 + 0.3 * n + speckle(s, s, 0.1))[..., None]
    tufts = (rng.random((s, s)) > 0.93)
    col[tufts] *= 0.62
    dry = (rng.random((s, s)) > 0.975)
    col[dry] = np.array([0.52, 0.47, 0.24])
    save(col, "field_grass.png")

    # Trampled earth: brown mud, small stones, a few grass blades left.
    n = fbm(s, s, 8, 3)
    col = np.array([0.36, 0.27, 0.18])[None, None, :] * (0.8 + 0.3 * n + speckle(s, s, 0.08))[..., None]
    stones = (rng.random((s, s)) > 0.965)
    col[stones] = np.array([0.46, 0.42, 0.37]) * (0.8 + 0.3 * rng.random())
    blades = (rng.random((s, s)) > 0.985)
    col[blades] = np.array([0.30, 0.33, 0.15])
    save(col, "field_dirt.png")

    # Rock: grey-brown, cracked.
    col = np.array([0.42, 0.39, 0.34])[None, None, :] * (0.7 + 0.45 * fbm(s, s, 3, 4)
                                                         + speckle(s, s, 0.07))[..., None]
    col[rng.random((s, s)) > 0.98] *= 0.55
    save(col, "field_rock.png")

    # Bark: dark vertical grain.
    w = wood_detail(s, s, "y")[..., 0]
    col = np.array([0.27, 0.20, 0.14])[None, None, :] * (w * 1.05)[..., None]
    save(col, "field_bark.png")

    # Leaves: clumps of dark green.
    n = fbm(s, s, 8, 3)
    col = np.array([0.16, 0.24, 0.10])[None, None, :] * (0.6 + 0.8 * n + speckle(s, s, 0.15))[..., None]
    save(col, "field_leaves.png")

    # Far hills: dark, hazy green-brown.
    col = np.array([0.20, 0.22, 0.15])[None, None, :] * (0.8 + 0.35 * fbm(s, s, 2, 4)
                                                         + speckle(s, s, 0.05))[..., None]
    save(col, "field_hills.png")

    # Blend map: where grass gives way to earth (grey levels, smooth, tiles).
    # 256 pixels = 256 m on the ground, big patches down to 2 m ones.
    n = fbm(256, 256, 4, 6)
    n = (n - n.min()) / (n.max() - n.min())
    Image.fromarray((n * 255).astype(np.uint8), "L").save(TEX / "field_blend.png")


if __name__ == "__main__":
    TEX.mkdir(parents=True, exist_ok=True)
    head_tiles()
    body_tiles()
    gear_tiles()
    prop_tiles()
    write_atlas()
    arena_textures()
    field_textures()
    print("done")
