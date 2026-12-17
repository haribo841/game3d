#!/usr/bin/env python3
"""Builds every pixel texture of Game3D. You do not need to run this:
the finished PNG files are already in art/textures/.

Run it again only if you change the concept art or the drawing code:
    python tools/make_textures.py        (needs Python 3 with numpy and Pillow)

What it makes (stage 3 of the target 3D model, docs/TEXTURES.md)
  art/textures/fighter_albedo.png  1024 x 512, the colour sheet ("atlas") with
                                   every body, gear, weapon and prop texture
  art/textures/fighter_mask.png    1024 x 512, the material mask: for every
                                   pixel of the atlas
                                     R  which colour group tints it (index x 32:
                                        none, skin, hair, cloth, cloth2,
                                        leather, metal, wood)
                                     G  roughness (0 shiny .. 255 matt)
                                     B  metallic (0 no .. 255 metal)
                                     A  tint strength (0 keep the colour as
                                        drawn .. 255 fully tinted)
  art/textures/fighter_mask_mips.png  the mask's smaller copies (512 x 256 down
                                   to 1 x 1, stacked): R takes the group most
                                   pixels have (never a mix), G, B, A the average
  art/textures/wounds.png          256 x 256, the small atlas: cut-through faces
                                   (body, metal, wood, leather, cloth, straw)
                                   and the wound/damage marks
  art/textures/arena_*.png         tiling textures for the arena walls and floor
  art/textures/blood_splat.png     a blood pool for the floor
  art/textures/field_*.png         the Step 3 battlefield (grass, earth, rock,
                                   trees, hills, and the grass/earth blend map)
  data/atlas_layout.gd             where each field sits on the big atlas
  data/wound_layout.gd             where each field sits on the small atlas

Every field of both atlases has a 4-pixel margin that repeats its edge
pixels, and starts on a multiple of 8 pixels. So the smaller copies the GPU
uses further away (512 x 256, 256 x 128, 128 x 64) never mix two fields.

The face, tunic, trousers, boots, skin and hatchet head are cut straight out
of art/concept_levy.jpg. Everything else is drawn here in the same style.
"""
from pathlib import Path

import numpy as np
from PIL import Image

if __package__:
    from . import make_wounds
else:
    import make_wounds

ROOT = Path(__file__).resolve().parent.parent
TEX = ROOT / "art" / "textures"
CONCEPT = ROOT / "art" / "concept_levy.jpg"
LAYOUT_GD = ROOT / "data" / "atlas_layout.gd"
SMALL_GD = ROOT / "data" / "wound_layout.gd"
LAYOUT_RECT = '\t"%s": Rect2i(%d, %d, %d, %d),'

GROUPS = ["none", "skin", "hair", "cloth", "cloth2", "leather", "metal", "wood"]
G = {name: i for i, name in enumerate(GROUPS)}
MASK_STEP = 32          # mask R = group index * 32 (read back in the shaders)
SMALL_STEP = 8          # small atlas: alpha = 255 - group index * 8 on cut faces

ATLAS_W, ATLAS_H = 1024, 512
SMALL_W, SMALL_H = 256, 256
MARGIN = 4              # pixels of repeated edge around every field
ALIGN = 8               # every field (with its margin) starts on a multiple of 8
S = 2                   # the new atlas has 2x the pixels of the old 512 x 256 one

# Roughness, metallic and tint strength of each group, unless a tile says
# otherwise (see Tile.set).
PROPS = {
    "none": (0.85, 0.0, 0.0),
    "skin": (0.7, 0.0, 1.0),
    "hair": (0.85, 0.0, 1.0),
    "cloth": (1.0, 0.0, 1.0),
    "cloth2": (1.0, 0.0, 1.0),
    "leather": (0.6, 0.0, 1.0),
    "metal": (0.6, 1.0, 1.0),
    "wood": (0.85, 0.0, 1.0),
}

rng = np.random.default_rng(20261212)
# The random numbers the old 512 x 256 atlas used up before the arena and
# battlefield textures were drawn. Starting from here keeps those textures
# exactly as they were.
ARENA_RNG_STATE = {"bit_generator": "PCG64",
                   "state": {"state": 63745710666258299871009554997664312934,
                             "inc": 184553839844917242941188248303210342859},
                   "has_uint32": 0, "uinteger": 4184302369}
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


def flat(h, w, v):
    return gray(np.full((h, w), v))


def lum(rgb):
    return rgb[..., 0] * 0.3 + rgb[..., 1] * 0.59 + rgb[..., 2] * 0.11


def posterize(rgb, levels=24):
    return np.round(np.clip(rgb, 0, 1) * levels) / levels


def yy(h, w):
    return np.mgrid[0:h, 0:w]


def old(h, w, oh, ow):
    """Where each pixel of an h x w field falls on the old oh x ow field, in
    old pixels (pixel k of the old field runs from k to k + 1). Lets the
    shapes keep their old places at the new size."""
    y, x = yy(h, w)
    return (y + 0.5) * oh / h, (x + 0.5) * ow / w


class Tile:
    """One field of the atlas: colour, colour group, roughness, metallic and
    tint strength for every pixel."""

    def __init__(self, name, w, h, group="none"):
        self.name = name
        self.w = w
        self.h = h
        self.rgb = np.zeros((h, w, 3))
        self.grp = np.full((h, w), G[group], dtype=int)
        r, m, t = PROPS[group]
        self.rough = np.full((h, w), r)
        self.metal = np.full((h, w), m)
        self.tint = np.full((h, w), t)

    def set(self, rgb, group=None, where=None, rough=None, metal=None, tint=None):
        if where is None:
            where = np.ones((self.h, self.w), dtype=bool)
        self.rgb[where] = rgb[where] if np.ndim(rgb) == 3 else rgb
        if group is not None:
            self.grp[where] = G[group]
            r, m, t = PROPS[group]
            self.rough[where] = r
            self.metal[where] = m
            self.tint[where] = t
        if rough is not None:
            self.rough[where] = rough
        if metal is not None:
            self.metal[where] = metal
        if tint is not None:
            self.tint[where] = tint
        return self

    def copy(self, name):
        t = Tile(name, self.w, self.h)
        t.rgb = self.rgb.copy()
        t.grp = self.grp.copy()
        t.rough = self.rough.copy()
        t.metal = self.metal.copy()
        t.tint = self.tint.copy()
        return t


TILES = []
SMALL = []


def add(tile):
    TILES.append(tile)
    return tile


# =========================================================== colour defaults
# Tints that reproduce the concept art. Detail textures are stored divided by
# these, so tint x detail gives back the concept colours; other tints (blond
# hair, blue cloth...) change the look without new textures. Measured on the
# old small crops, so the colours stay exactly as before.

def ref_color(rgb, pct=97):
    flat_ = rgb.reshape(-1, 3)
    return np.clip(np.percentile(flat_, pct, axis=0), 0.05, 1.0)


def _old_tints():
    face = mirror_crop((563, 116, 593, 246), (32, 40))
    fy, _ = yy(40, 32)
    face_hair = (lum(face) < 0.36) & (fy < 12)
    skin_arm = crop((749, 404, 791, 468), (16, 32))
    skin_pix = np.concatenate([face[~face_hair].reshape(-1, 3), skin_arm.reshape(-1, 3)])
    return {
        "skin": ref_color(skin_pix, 96),
        "hair": ref_color(crop((560, 72, 640, 122), (32, 20)), 96),
        "cloth": ref_color(np.concatenate([crop((574, 380, 684, 490), (32, 32)),
                                           crop((560, 300, 640, 380), (32, 32))]), 96),
        "cloth2": ref_color(crop((551, 566, 591, 700), (16, 32)), 96),
        "leather": ref_color(crop((528, 728, 612, 790), (16, 16)), 96),
        "metal": np.array([0.82, 0.84, 0.88]),
        "wood": np.array([0.55, 0.40, 0.26]),
    }


TINTS = _old_tints()

# Concept crops at the new sizes.
FACE = mirror_crop((563, 116, 593, 246), (64, 64))
TUNIC_FRONT = crop((568, 256, 682, 370), (64, 64))
TUNIC_PLAIN = crop((574, 380, 684, 490), (64, 64))
TUNIC_PLAIN2 = crop((560, 300, 640, 380), (64, 64))
TUNIC_LOWER = crop((574, 380, 684, 462), (64, 48))
TROUSERS = crop((551, 566, 591, 700), (32, 64))
BOOT = crop((528, 728, 612, 790), (32, 32))
SKIN_ARM = crop((749, 404, 791, 468), (32, 64))
AXE_HEAD = crop((316, 362, 412, 492), (64, 32))

_fy, _fx = old(64, 64, 40, 32)
FACE_HAIR = (lum(FACE) < 0.36) & (_fy < 12)


def detail(rgb, group):
    return np.clip(rgb / TINTS[group], 0, 1)


# ============================================================ material looks
# All of these return "detail" images (0..1) for a tinted group. s is how
# many pixels make one pixel of the old atlas (1 = the old look exactly).

def hair_detail(h, w, s=S):
    base = 0.62 + 0.22 * fbm(h, w, 2, 3)
    streak = np.zeros((h, w))
    for _ in range(w * 2):
        x = rng.integers(0, w)
        y = rng.integers(0, h)
        ln = rng.integers(2 * s, 6 * s)
        streak[y:y + ln, x] -= rng.uniform(0.08, 0.2)
    patches = (fbm(h, w, 4, 2) > 0.62) * 0.18
    return gray(base + streak + patches + speckle(h, w, 0.04))


def skin_detail(h, w):
    return gray(0.9 + 0.06 * fbm(h, w, 2, 2) + speckle(h, w, 0.025))


def cloth_detail(h, w):
    y, x = yy(h, w)
    weave = ((x + y) % 2) * 0.03
    return gray(0.74 + 0.18 * fbm(h, w, 3, 3) + weave + speckle(h, w, 0.04))


def quilted(h, w, s=S):
    """Gambeson: padded diamonds with stitching."""
    y, x = yy(h, w)
    v = 0.82 + 0.08 * fbm(h, w, 3, 2)
    p = 8 * s
    d1 = (x + y) % p
    d2 = (x - y) % p
    stitch = (d1 == 0) | (d2 == 0)
    puff = 0.09 * (np.minimum(np.minimum(d1, p - d1), np.minimum(d2, p - d2)) / (p / 2))
    v = v + puff - stitch * 0.25
    return gray(v + speckle(h, w, 0.03))


def leather_detail(h, w, s=S):
    v = 0.72 + 0.2 * fbm(h, w, 3, 3) + speckle(h, w, 0.04)
    for _ in range(h * w // 180):           # short scratches
        x = rng.integers(0, w)
        y = rng.integers(0, h)
        for k in range(int(rng.integers(1, 2 * s + 1))):
            if 0 <= y + k < h and 0 <= x + k < w:
                v[y + k, x + k] -= 0.16
    return gray(v)


def mail_detail(h, w, s=S):
    """Rows of little rings, each row shifted by half a ring."""
    y, x = yy(h, w)
    if s == 1:
        row = y // 2
        offs = (row % 2) * 2
        ring = ((x + offs) % 4)
        v = np.where(ring == 0, 0.35, np.where(ring == 2, 0.55, 0.85))
        v = np.where(y % 2 == 1, v * 0.82, v)
    else:
        # A ring is 4 pixels wide and 3 high: bright top, sides, a dark hole.
        ring = np.array([[0.50, 0.95, 0.95, 0.50],
                         [0.85, 0.28, 0.28, 0.85],
                         [0.42, 0.68, 0.68, 0.42]])
        row = y // 3
        v = ring[y % 3, (x + (row % 2) * 2) % 4]
    v = v + 0.1 * fbm(h, w, 2, 2) + speckle(h, w, 0.04)
    return gray(v)


def _paint_rivets(v, s):
    h, w = v.shape
    for ry in (2 * s, h - 1 - 2 * s):
        for rx in range(2 * s, w - s, 6 * s):
            if s == 1:
                v[ry, rx] = 1.0
                if rx + 1 < w:
                    v[ry, rx + 1] = 0.45
            else:
                v[ry - 1:ry + 1, rx - 1:rx + 1] = 0.75
                v[ry - 1, rx - 1] = 1.0
                v[ry + 1, rx - 1:rx + 2] = 0.42
                v[ry - 1:ry + 2, rx + 1] = 0.42


def plate_detail(h, w, ridge=True, rivets=True, s=S):
    y, x = yy(h, w)
    v = 0.62 + 0.22 * (1 - np.abs(x / (w - 1) - 0.42) * 1.6)
    v = v + 0.06 * fbm(h, w, 2, 2) + speckle(h, w, 0.015)
    if ridge:
        cx = w // 2
        v[:, cx:cx + max(1, s // 2)] += 0.22
        v[:, cx - max(1, s // 2):cx] -= 0.1
    e = max(1, s // 2)
    edge = (x < e) | (x >= w - e) | (y < e) | (y >= h - e)
    v[edge] -= 0.22
    if rivets:
        _paint_rivets(v, s)
    return gray(v)


def metal_plain(h, w, base=0.7):
    return gray(base + 0.12 * fbm(h, w, 2, 2) + speckle(h, w, 0.035))


def wood_detail(h, w, along="y", s=1):
    """Wood grain. along = direction of the grain lines. (s=1: the arena and
    battlefield textures, which must stay as they were.)"""
    y, x = yy(h, w)
    n = fbm(h, w, 2, 3)
    if along == "y":
        g = np.sin((x + n * 6 * s) * 2.2 / s) * 0.5 + 0.5
    else:
        g = np.sin((y + n * 6 * s) * 2.2 / s) * 0.5 + 0.5
    v = 0.68 + 0.16 * g + 0.1 * n + speckle(h, w, 0.04)
    knots = rng.random((h, w)) > 0.995
    v[knots] -= 0.3
    return gray(v)


def wood_end(h, w, s=S):
    y, x = yy(h, w)
    r = np.sqrt((x - w / 2 + 0.5) ** 2 + (y - h / 2 + 0.5) ** 2)
    v = 0.78 + 0.12 * np.sin(r * 1.7 / s + fbm(h, w, 2, 2) * 3) + speckle(h, w, 0.03)
    return gray(v)


# ============================================================== head tiles
# Face 64 x 64, profile 32 x 64, back and top 64 x 64; one shared eye and
# one shared ear field. Helmets are painted on these (face_helm, side_helm...).

FW, FH = 64, 64         # face, back and top of the head
PW, PH = 32, 64         # profile (side of the head)


def face_with_beard(t):
    oy, ox = old(t.h, t.w, 40, 32)
    beard = ((oy >= 27) | ((oy >= 17) & ((ox < 4) | (ox >= 28)))) & (oy < 39)
    beard &= ~((oy >= 29) & (oy < 31) & (ox >= 11) & (ox < 21))     # keep the mouth
    t.set(hair_detail(t.h, t.w) * 0.85, "hair", beard)
    return t


def head_tiles():
    # Plain face straight from the concept art.
    face = Tile("face_plain", FW, FH)
    face.set(detail(FACE, "skin"), "skin")
    face.set(detail(FACE, "hair"), "hair", FACE_HAIR)
    add(face)
    add(face_with_beard(face.copy("face_beard")))

    oy, ox = old(FH, FW, 40, 32)

    def helm_over(src, name):
        t = src.copy(name)
        cap = oy < 14
        t.set(plate_detail(FH, FW, ridge=True, rivets=False), "metal", cap, rough=0.6)
        rim = (oy >= 12) & (oy < 14)
        t.set(flat(FH, FW, 0.55), "metal", rim)
        nasal = (ox >= 14) & (ox < 18) & (oy >= 12) & (oy < 26)
        t.set(flat(FH, FW, 0.9) - ((ox >= 17) & (ox < 18))[..., None] * 0.3, "metal", nasal, rough=0.6)
        return t

    def coif_over(src, name):
        t = src.copy(name)
        ring = (oy < 10) | (ox < 5) | (ox >= 27) | (oy >= 34)
        t.set(mail_detail(FH, FW), "metal", ring, rough=0.7)
        return t

    def cap_over(src, name):
        t = src.copy(name)
        cap = oy < 11
        t.set(leather_detail(FH, FW), "leather", cap)
        t.set(flat(FH, FW, 0.5), "leather", (oy >= 9) & (oy < 11))
        y, _ = yy(FH, FW)
        stitch = cap & (np.abs(ox - 16) < 0.5) & (y % 3 == 0)
        t.set(flat(FH, FW, 0.35), "leather", stitch)
        return t

    beard = TILES[-1]
    add(helm_over(face, "face_helm"))
    add(helm_over(beard, "face_helm_beard"))
    add(coif_over(face, "face_coif"))
    add(coif_over(beard, "face_coif_beard"))
    add(cap_over(face, "face_cap"))
    add(cap_over(beard, "face_cap_beard"))

    great = Tile("face_great", FW, FH)
    great.set(plate_detail(FH, FW, ridge=True, rivets=True), "metal", rough=0.6)
    slit = (oy >= 14) & (oy < 16) & (ox >= 4) & (ox < 28) & (np.abs(ox - 16) > 1.2)
    great.set(flat(FH, FW, 0.08), "metal", slit, rough=0.9, metal=0.0, tint=0.0)
    holes = (oy >= 24) & (oy < 33) & (np.floor(oy) % 3 == 0) & (ox >= 19) & (ox < 27) & (np.floor(ox) % 3 == 0)
    great.set(flat(FH, FW, 0.1), "metal", holes, rough=0.9, metal=0.0, tint=0.0)
    add(great)

    # Sides: the face is towards the RIGHT edge of the tile.
    jag = (fbm(1, 32, 4, 1)[0] * 6).astype(int)
    py, px = old(PH, PW, 40, 32)
    pj = jag[np.floor(px).astype(int)]

    def side_plain(name):
        t = Tile(name, PW, PH)
        t.set(skin_detail(PH, PW), "skin")
        hair = (py < 15 + pj // 2) | ((px < 13) & (py < 33 + pj // 3))
        t.set(hair_detail(PH, PW), "hair", hair)
        ear = ((px - 18.5) ** 2 / 9 + (py - 21.5) ** 2 / 16) <= 1
        inner = ((px - 18.5) ** 2 / 3 + (py - 21.5) ** 2 / 8) <= 1
        t.set(flat(PH, PW, 0.72) + inner[..., None] * 0.1, "skin", ear & ~hair)
        return t

    add(side_plain("side_plain"))
    t = side_plain("side_helm")
    t.set(plate_detail(PH, PW, ridge=False, rivets=False), "metal", py < 17, rough=0.6)
    t.set(flat(PH, PW, 0.55), "metal", (py >= 15) & (py < 17))
    add(t)
    add(Tile("side_coif", PW, PH).set(mail_detail(PH, PW), "metal", rough=0.7))
    t = side_plain("side_cap")
    t.set(leather_detail(PH, PW), "leather", py < 12)
    t.set(flat(PH, PW, 0.5), "leather", (py >= 10) & (py < 12))
    add(t)
    add(Tile("side_great", PW, PH).set(plate_detail(PH, PW, ridge=False, rivets=True), "metal", rough=0.6))

    bj = jag[np.floor(ox).astype(int)]

    def back_plain(name):
        t = Tile(name, FW, FH)
        t.set(skin_detail(FH, FW), "skin")
        t.set(hair_detail(FH, FW), "hair", oy < 33 + bj // 3)
        return t

    add(back_plain("back_plain"))
    t = back_plain("back_helm")
    t.set(plate_detail(FH, FW, ridge=True, rivets=False), "metal", oy < 17, rough=0.6)
    t.set(flat(FH, FW, 0.55), "metal", (oy >= 15) & (oy < 17))
    add(t)
    add(Tile("back_coif", FW, FH).set(mail_detail(FH, FW), "metal", rough=0.7))
    t = back_plain("back_cap")
    t.set(leather_detail(FH, FW), "leather", oy < 12)
    t.set(flat(FH, FW, 0.5), "leather", (oy >= 10) & (oy < 12))
    add(t)
    add(Tile("back_great", FW, FH).set(plate_detail(FH, FW, ridge=True, rivets=True), "metal", rough=0.6))

    ty, tx = old(FH, FW, 32, 32)
    add(Tile("top_plain", FW, FH).set(hair_detail(FH, FW), "hair"))
    t = Tile("top_helm", FW, FH).set(metal_plain(FH, FW, 0.74), "metal", rough=0.6)
    t.set(flat(FH, FW, 0.95), "metal", (np.abs(tx - 16) < 0.75) | (np.abs(ty - 16) < 0.75))
    add(t)
    add(Tile("top_coif", FW, FH).set(mail_detail(FH, FW), "metal", rough=0.7))
    t = Tile("top_cap", FW, FH).set(leather_detail(FH, FW), "leather")
    y, x = yy(FH, FW)
    t.set(flat(FH, FW, 0.4), "leather", ((np.abs(tx - 16) < 0.5) | (np.abs(ty - 16) < 0.5)) & ((x + y) % 4 < 2))
    add(t)
    add(Tile("top_great", FW, FH).set(plate_detail(FH, FW, ridge=True, rivets=True), "metal", rough=0.6))

    # The shared eye: white, a dark iris, the upper lid; skin round it. The
    # eye solid is twice as wide as it is high, so the drawing is squeezed.
    n = 16
    y, x = yy(n, n)
    u = (x + 0.5) / n - 0.5
    v = (y + 0.5) / n - 0.5
    eye = Tile("eye", n, n).set(skin_detail(n, n) * 0.92, "skin")
    almond = (u / 0.47) ** 2 + (v / 0.36) ** 2 <= 1
    eye.set(np.array([0.78, 0.74, 0.68]) * np.ones((n, n, 3)), "none", almond, rough=0.6)
    iris = (u / 0.17) ** 2 + ((v + 0.02) / 0.34) ** 2 <= 1
    eye.set(np.array([0.27, 0.19, 0.12]) * np.ones((n, n, 3)), "none", almond & iris, rough=0.6)
    pupil = (u / 0.07) ** 2 + ((v + 0.02) / 0.16) ** 2 <= 1
    eye.set(np.array([0.06, 0.05, 0.05]) * np.ones((n, n, 3)), "none", almond & pupil, rough=0.55)
    lid = almond & (v < -0.2)
    eye.set(flat(n, n, 0.42), "skin", lid)
    add(eye)

    # The shared ear: skin with the darker fold inside.
    ear = Tile("ear", n, n).set(skin_detail(n, n) * 0.95, "skin")
    rim = (u / 0.45) ** 2 + (v / 0.47) ** 2 <= 1
    fold = ((u + 0.05) / 0.22) ** 2 + (v / 0.3) ** 2 <= 1
    ear.set(flat(n, n, 0.86), "skin", rim & ~fold)
    ear.set(flat(n, n, 0.66), "skin", fold)
    ear.set(flat(n, n, 0.55), "skin", ((u + 0.05) / 0.08) ** 2 + ((v + 0.04) / 0.1) ** 2 <= 1)
    add(ear)


# ============================================================== body tiles
# Chest and back 64 x 64 (sides too), belly and seat 64 x 48 front and back,
# upper arm, forearm, thigh and shin 32 x 64 (shared by both sides), hands
# and feet 32 x 32 with their own soles, breastplate 128 x 128 front and
# 64 x 128 back.

def _belted_tiles(name, group, surface=None, rough=None):
    width, height = 64, 48
    y, x = old(height, width, 32, 32)
    belt = (y >= 1) & (y < 5)
    buckle = belt & (x >= 14) & (x < 18)
    for suffix in ("", "_back"):
        rgb = surface(height, width) if surface else detail(TUNIC_LOWER, group)
        tile = Tile(name + suffix, width, height).set(rgb, group, rough=rough)
        tile.set(leather_detail(height, width) * 0.8, "leather", belt)
        if not suffix:
            tile.set(flat(height, width, 0.9), "metal", buckle, rough=0.6)
        add(tile)


def body_tiles():
    T = 64
    oy, ox = old(T, T, 32, 32)
    # Tunic, straight from the concept. The front shows the V neck and lacing.
    tf = Tile("tunic_front", T, T)
    tf.set(detail(TUNIC_FRONT, "cloth"), "cloth")
    brightness = lum(TUNIC_FRONT)
    skin = (brightness > 0.5) & (TUNIC_FRONT[..., 0] > TUNIC_FRONT[..., 2] + 0.12) & (oy < 12)
    tf.set(detail(TUNIC_FRONT, "skin"), "skin", skin)
    add(tf)
    add(Tile("tunic_back", T, T).set(detail(TUNIC_PLAIN, "cloth"), "cloth"))
    add(Tile("tunic_side", T, T).set(detail(TUNIC_PLAIN2, "cloth"), "cloth"))

    _belted_tiles("tunic_lower", "cloth")

    neck_hole = ((ox - 16) ** 2 / 30 + (oy + 0.5) ** 2 / 16) <= 1
    for name, fn, group in (("gambeson", quilted, "cloth"), ("jerkin", leather_detail, "leather"),
                            ("mail", mail_detail, "metal")):
        rough = 0.55 if name == "mail" else None
        front = Tile(name + "_front", T, T).set(fn(T, T), group, rough=rough)
        front.set(skin_detail(T, T), "skin", neck_hole)
        if name == "jerkin":
            laces = (np.abs(ox - 16) < 0.4) | ((np.abs(ox - 16) < 2.6) & (np.floor(oy) % 4 == 0) & (oy > 5))
            front.set(flat(T, T, 0.35), "leather", laces & (oy < 24) & ~neck_hole)
        if name == "gambeson":
            front.set(flat(T, T, 0.6), "cloth", np.abs(ox - 16) < 0.5)
        add(front)
        add(Tile(name + "_back", T, T).set(fn(T, T), group, rough=rough))
        add(Tile(name + "_side", T, T).set(fn(T, T), group, rough=rough))
        _belted_tiles(name + "_lower", group, fn, rough)

    LW, LH = 64, 48
    ly, _ = old(LH, LW, 32, 32)
    # The breastplate: a ridge down the middle, rivets round the edge, a
    # rolled rim at the neck, lames at the waist, shading that makes it look
    # curved.
    BW, BH = 128, 128
    by, bx = old(BH, BW, 32, 32)
    pf = Tile("plate_front", BW, BH).set(plate_detail(BH, BW, ridge=True, rivets=True, s=4), "metal", rough=0.6)
    hole = ((bx - 16) ** 2 / 30 + (by + 0.5) ** 2 / 16) <= 1
    rim = (((bx - 16) ** 2 / 36 + (by + 0.5) ** 2 / 22) <= 1) & ~hole
    pf.set(flat(BH, BW, 0.98), "metal", rim, rough=0.55)
    pf.set(skin_detail(BH, BW), "skin", hole)
    y, _ = yy(BH, BW)
    lames = (y > BH * 0.72) & ((y - int(BH * 0.72)) % 10 == 0)
    pf.set(flat(BH, BW, 0.45), "metal", lames & ~hole)
    add(pf)
    PBW = 64
    pb = Tile("plate_back", PBW, BH).set(plate_detail(BH, PBW, ridge=True, rivets=True, s=2), "metal", rough=0.6)
    y, _ = yy(BH, PBW)
    pb.set(flat(BH, PBW, 0.45), "metal", (y > BH * 0.72) & ((y - int(BH * 0.72)) % 10 == 0))
    add(pb)
    add(Tile("plate_side", T, T).set(plate_detail(T, T, ridge=False, rivets=True), "metal", rough=0.6))
    for back in (False, True):
        pl = Tile("plate_lower" + ("_back" if back else ""), LW, LH).set(mail_detail(LH, LW), "metal", rough=0.7)
        for band in range(4):
            rows = (ly >= band * 6) & (ly < band * 6 + 5)
            edge = (ly >= band * 6 + 4) & (ly < band * 6 + 5)
            pl.set(plate_detail(LH, LW, ridge=False, rivets=False) - edge[..., None] * 0.2, "metal", rows,
                   rough=0.6)
        add(pl)

    # Limbs (narrow tiles, top of the tile = towards the body).
    W, H = 32, 64
    ay, _ = old(H, W, 32, 16)
    t = Tile("sleeve_tunic", W, H).set(detail(SKIN_ARM, "skin"), "skin")
    t.set(detail(TUNIC_PLAIN[:, :32], "cloth"), "cloth", ay < 17)
    t.set(detail(TUNIC_PLAIN[:, :32], "cloth") * 0.7, "cloth", (ay >= 15) & (ay < 17))
    add(t)
    add(Tile("sleeve_gambeson", W, H).set(quilted(H, W), "cloth"))
    t = Tile("sleeve_jerkin", W, H).set(detail(SKIN_ARM, "skin"), "skin")
    t.set(leather_detail(H, W), "leather", ay < 14)
    add(t)
    add(Tile("sleeve_mail", W, H).set(mail_detail(H, W), "metal", rough=0.7))
    add(Tile("forearm_skin", W, H).set(detail(SKIN_ARM, "skin"), "skin"))
    t = Tile("forearm_bracer", W, H).set(detail(SKIN_ARM, "skin"), "skin")
    t.set(leather_detail(H, W), "leather", ay >= 10)
    t.set(flat(H, W, 0.4), "leather", (ay >= 10) & (np.floor(ay) % 5 == 0))
    add(t)
    add(Tile("forearm_vambrace", W, H).set(plate_detail(H, W, ridge=True, rivets=True), "metal", rough=0.6))
    add(Tile("leg_trousers", W, H).set(detail(TROUSERS, "cloth2"), "cloth2"))
    add(Tile("leg_mail", W, H).set(mail_detail(H, W), "metal", rough=0.7))
    add(Tile("shin_trousers", W, H).set(detail(TROUSERS[::-1], "cloth2"), "cloth2"))
    add(Tile("shin_mail", W, H).set(mail_detail(H, W), "metal", rough=0.7))
    add(Tile("shin_greave", W, H).set(plate_detail(H, W, ridge=True, rivets=True), "metal", rough=0.6))

    n = 32
    hy, hx = old(n, n, 16, 16)
    t = Tile("hand_skin", n, n).set(detail(SKIN_ARM[16:48], "skin"), "skin")
    t.set(flat(n, n, 0.7), "skin", (hy >= 11) & (hy < 11.5) & (np.floor(hx) % 4 != 3))
    add(t)
    t = Tile("hand_gauntlet", n, n).set(metal_plain(n, n, 0.72), "metal", rough=0.6)
    t.set(flat(n, n, 0.4), "metal", (hy % 4 >= 3) & (hy % 4 < 3.5))
    add(t)
    add(Tile("boot", n, n).set(detail(BOOT, "leather"), "leather"))
    add(Tile("boot_sole", n, n).set(leather_detail(n, n) * 0.45, "leather", rough=0.9))
    add(Tile("foot_bare", n, n).set(skin_detail(n, n) * 0.92, "skin"))
    y, x = yy(n, n)
    sole = Tile("sole_bare", n, n).set(skin_detail(n, n) * 0.8, "skin", rough=0.9)
    sole.set(flat(n, n, 0.62), "skin", (y % 6 == 0) & (x > 3) & (x < 28))      # creases and dirt
    add(sole)
    add(Tile("neck_skin", n, n).set(skin_detail(n, n) * 0.88, "skin"))
    add(Tile("neck_mail", n, n).set(mail_detail(n, n), "metal", rough=0.7))
    add(Tile("skin", n, n).set(skin_detail(n, n), "skin"))


# ============================================================ weapons, gear
# Blades 32 x 96, axe heads 64 x 32, shields 64 x 64 per side.

def gear_tiles():
    W, H = 32, 96
    y, x = yy(H, W)
    v = 0.78 + 0.1 * fbm(H, W, 2, 3) + speckle(H, W, 0.015)
    v += 0.03 * np.sin(y * 0.9 + fbm(H, W, 4, 2) * 4)       # grinding marks along the blade
    v[:, 14:18] -= 0.18                                       # fuller down the middle
    v[:, 14] -= 0.06
    v[:, 17] += 0.1
    v[:, 0:2] = 1.0
    v[:, 30:32] = 1.0                                         # bright sharpened edges
    v[:, 2:4] = 0.92
    v[:, 28:30] = 0.92
    blade = Tile("blade", W, H).set(gray(v), "metal", rough=0.5)
    blade.set(gray(v), "metal", (x < 4) | (x >= 28), rough=0.45)
    add(blade)
    n = 32
    add(Tile("metal_plain", n, n).set(metal_plain(n, n, 0.75), "metal", rough=0.6))
    add(Tile("metal_dark", n, n).set(metal_plain(n, n, 0.5), "metal", rough=0.7))
    add(Tile("axe_head", 64, 32).set(detail(AXE_HEAD, "metal"), "metal", rough=0.6))
    add(Tile("wood_handle", 32, 64).set(wood_detail(64, 32, "y", S), "wood"))
    add(Tile("wood_end", n, n).set(wood_end(n, n), "wood"))
    gy, gx = old(n, n, 16, 16)
    grip = 0.6 + 0.25 * ((np.floor(gx + gy) % 4) < 2) + speckle(n, n, 0.04)
    add(Tile("grip", n, n).set(gray(grip), "leather"))

    # Shields: wooden planks, team paint, iron boss and rim.
    T = 64
    oy, ox = old(T, T, 32, 32)
    r = np.sqrt((ox - 16) ** 2 + (oy - 16) ** 2)
    planks = wood_detail(T, T, "y", S)
    planks[np.floor(ox) % 8 == 0] *= 0.6
    face = Tile("shield_round", T, T).set(planks, "wood")
    paint = (r < 14) & ((np.abs(ox - 16) < 4) | (np.abs(oy - 16) < 4) | (r > 10.5))
    face.set(cloth_detail(T, T) * 0.95, "cloth", paint, rough=0.8)
    face.set(metal_plain(T, T, 0.6), "metal", r >= 14.5, rough=0.6)
    face.set(metal_plain(T, T, 0.8) + (r < 2)[..., None] * 0.2, "metal", r < 4.5, rough=0.6)
    nails = (np.abs(r - 15.2) < 0.5) & (np.floor(np.arctan2(oy - 16, ox - 16) * 24 / np.pi) % 4 == 0)
    face.set(flat(T, T, 0.95), "metal", nails, rough=0.6)
    add(face)
    back = Tile("shield_back", T, T).set(planks * 0.85, "wood")
    back.set(leather_detail(T, T) * 0.7, "leather", (oy >= 13) & (oy < 19) & (ox > 5) & (ox < 27))
    add(back)
    add(Tile("shield_rim", n, n).set(metal_plain(n, n, 0.55), "metal", rough=0.6))
    ky, kx = old(T, T, 40, 32)
    kite = Tile("shield_kite", T, T).set(wood_detail(T, T, "y", S), "wood")
    stripe = (np.abs(kx - 16) < 4) | ((ky >= 10) & (ky < 17))
    kite.set(cloth_detail(T, T), "cloth", ~stripe, rough=0.8)
    kite.set(flat(T, T, 0.92) * 0.75, "cloth", stripe, rough=0.8)
    edge = (kx < 2) | (kx >= 30) | (ky < 2)
    kite.set(metal_plain(T, T, 0.6), "metal", edge, rough=0.6)
    add(kite)


# ================================================================= props

def prop_tiles():
    T = 64
    oy, ox = old(T, T, 32, 32)
    crate = wood_detail(T, T, "x", S)
    crate[np.floor(oy) % 8 == 0] *= 0.6
    frame = (ox < 3) | (ox >= 29) | (oy < 3) | (oy >= 29) | (np.abs(ox - oy) < 2)
    crate[frame] = wood_detail(T, T, "y", S)[frame] * 0.8
    add(Tile("crate", T, T).set(crate, "wood"))
    staves = wood_detail(T, T, "y", S)
    staves[np.floor(ox) % 6 == 0] *= 0.6
    barrel = Tile("barrel_side", T, T).set(staves, "wood")
    barrel.set(metal_plain(T, T, 0.45), "metal", ((oy >= 4) & (oy < 7)) | ((oy >= 25) & (oy < 28)), rough=0.6)
    add(barrel)
    r = np.sqrt((ox - 16) ** 2 + (oy - 16) ** 2)
    top = Tile("barrel_top", T, T).set(wood_detail(T, T, "x", S), "wood")
    top.set(metal_plain(T, T, 0.45), "metal", r > 13.5, rough=0.6)
    add(top)
    straw = np.array([0.80, 0.66, 0.32])[None, None, :] * (0.75 + 0.3 * rng.random((T, T)))[..., None]
    for _ in range(240):
        sx, sy = rng.integers(0, T, 2)
        straw[sy:sy + rng.integers(4, 10), sx] *= 0.7
    add(Tile("straw", T, T).set(straw, "none", rough=0.95))
    y, x = yy(T, T)
    sack = np.array([0.62, 0.52, 0.36])[None, None, :] * (0.85 + 0.15 * (((x % 2) ^ (y % 2)) > 0)
                                                           + speckle(T, T, 0.05))[..., None]
    add(Tile("sack", T, T).set(sack, "none", rough=1.0))


# ======================================================= small atlas
# Cut-through faces: body 64 x 64, the rest 32 x 32. Raw colours (group
# "none"), except the thin skin rim of a body cut and the metal, leather and
# cloth faces, which take the fighter's own colours.

MUSCLE = np.array([0.55, 0.07, 0.06])
FAT = np.array([0.88, 0.76, 0.46])
BONE = np.array([0.92, 0.88, 0.76])
MARROW = np.array([0.45, 0.08, 0.07])
BRAIN = np.array([0.80, 0.55, 0.55])


def flesh_tile(name, kind, n=64):
    y, x = yy(n, n)
    c = (n - 1) / 2
    dx = (x - c) / c
    dy = (y - c) / c
    sq = np.maximum(np.abs(dx), np.abs(dy))      # follows the boxy outline of a cut
    rd = np.sqrt(dx * dx + dy * dy)
    t = Tile(name, n, n)
    fibre = 0.85 + 0.25 * fbm(n, n, 4, 2) + speckle(n, n, 0.08)
    fibre += 0.06 * np.sin((x + y) * 0.9 + fbm(n, n, 3, 2) * 5)            # muscle fibres
    col = MUSCLE[None, None, :] * fibre[..., None]
    ones = np.ones((n, n, 1))
    if kind == "limb":
        col = np.where((rd < 0.36)[..., None], BONE * (0.95 + speckle(n, n, 0.04))[..., None], col)
        col = np.where(((rd >= 0.3) & (rd < 0.36))[..., None], BONE * 0.8 * ones, col)     # hard outer bone
        col = np.where((rd < 0.16)[..., None], MARROW[None, None, :] * ones, col)
    elif kind == "torso":
        spine = np.sqrt(dx ** 2 + (dy - 0.62) ** 2) < 0.2
        col = np.where(spine[..., None], BONE * ones, col)
        col = np.where((np.sqrt(dx ** 2 + (dy - 0.62) ** 2) < 0.08)[..., None], np.array([0.85, 0.75, 0.6]) * ones,
                       col)
        ribs = (sq > 0.66) & (sq < 0.76) & (((x + y) // 2) % 5 < 3)
        col = np.where(ribs[..., None], BONE * 0.9 * ones, col)
        organs = ((dx + 0.25) ** 2 + (dy + 0.15) ** 2 < 0.12) | ((dx - 0.3) ** 2 + (dy + 0.1) ** 2 < 0.1)
        col = np.where(organs[..., None], np.array([0.38, 0.05, 0.08]) * fibre[..., None], col)
    elif kind == "head":
        skull = sq > 0.72
        brain = BRAIN * (0.85 + 0.25 * (np.sin(x * 0.65 + fbm(n, n, 3, 2) * 6) > 0.3))[..., None]
        col = np.where(skull[..., None], BONE * ones, brain)
    t.set(col, "none", rough=0.6)
    if kind != "head":
        t.set(ones * FAT, "none", (sq > 0.8) & (sq <= 0.9), rough=0.6)
    rim = sq > 0.9
    t.set(skin_detail(n, n), "skin", rim)
    return t


def small_tiles():
    SMALL.extend([
        flesh_tile("cap_limb", "limb"),
        flesh_tile("cap_torso", "torso"),
        flesh_tile("cap_head", "head"),
    ])
    n = 32
    y, x = yy(n, n)
    metal = gray(0.95 + speckle(n, n, 0.035) - ((x + y) % 9 == 0) * 0.1)
    SMALL.append(Tile("cap_metal", n, n).set(metal, "metal", rough=0.2))
    wood = np.array([0.86, 0.72, 0.5]) * (0.95 + 0.04 * np.sin(y * 0.8 + fbm(n, n, 2, 2) * 4)
                                          + speckle(n, n, 0.04))[..., None]
    SMALL.append(Tile("cap_wood", n, n).set(wood, "none", rough=0.9))
    # Leather: a darker core between the two lighter faces of the hide.
    lv = 0.62 + 0.25 * np.abs((y - 15.5) / 15.5) + speckle(n, n, 0.05)
    SMALL.append(Tile("cap_leather", n, n).set(gray(lv), "leather"))
    # Cloth: loose threads in rows.
    cv = 0.6 + 0.3 * ((y // 2) % 2) + 0.15 * (rng.random((n, n)) > 0.7) - 0.1 * (x % 3 == 0)
    SMALL.append(Tile("cap_cloth", n, n).set(gray(cv), "cloth"))
    straw_cut = np.array([0.85, 0.72, 0.36]) * (0.8 + 0.3 * rng.random((n, n)))[..., None]
    SMALL.append(Tile("cap_straw", n, n).set(straw_cut, "none", rough=0.95))


# ============================================================== clothes
# The clothes and light armour of the first batch from Dwarf Fortress's
# clothing chart (shirt, vest, coat, braies, loincloth, trousers, leather
# leggings, socks, sandals, shoes, high boots, mail chausses, gloves,
# mittens, hood, turban) and bare skin. Drawn after everything else, from a
# copy of the random numbers, so the older fields stay exactly as they were.

LINEN = np.array([0.86, 0.82, 0.71])     # undyed linen: shirts, braies, loincloths (not tinted)


def linen(h, w):
    y, x = yy(h, w)
    v = 0.9 + 0.07 * fbm(h, w, 3, 2) + ((x + y) % 2) * 0.025 + speckle(h, w, 0.03)
    return np.clip(LINEN * v[..., None], 0, 1)


def folds(h, w, along="y", k=0.7, amount=0.06):
    """Soft folds of cloth: stripes of shade along the given direction."""
    y, x = yy(h, w)
    n = fbm(h, w, 2, 2)
    t = x if along == "y" else y
    return amount * np.sin(t * k / S + n * 5)


def wool(h, w):
    """Heavier, coarser cloth for coats and hoods."""
    y, x = yy(h, w)
    rib = ((x // 2 + y // 3) % 2) * 0.05
    return gray(0.7 + 0.16 * fbm(h, w, 3, 3) + rib + speckle(h, w, 0.05))


def clothing_tiles():
    T = 64
    oy, ox = old(T, T, 32, 32)

    # Shirt: undyed linen, a slit at the neck with laces, folds.
    sf = Tile("shirt_front", T, T, "none")
    sf.set(linen(T, T) * (1 + folds(T, T))[..., None], "none")
    slit = (oy < 9) & (np.abs(ox - 16) < (9 - oy) * 0.33 + 0.6)
    sf.set(skin_detail(T, T), "skin", slit)
    laces = (oy < 8) & ((np.abs(np.abs(ox - 16) - (9 - oy) * 0.33 - 0.9) < 0.45) | ((np.floor(oy) % 3 == 0) & (np.abs(ox - 16) < 2.2))) & ~slit
    sf.set(flat(T, T, 0.5) * LINEN, "none", laces)
    sf.set(linen(T, T) * 0.8, "none", (oy < 1.2) & ~slit)          # collar
    add(sf)
    add(Tile("shirt_back", T, T, "none").set(linen(T, T) * (1 + folds(T, T, k=0.5))[..., None], "none"))

    # Leather vest: closed down the front with toggles; the tunic shows at the neck.
    vf = Tile("vest_front", T, T).set(leather_detail(T, T), "leather")
    v_neck = (oy < 10) & (np.abs(ox - 16) < (10 - oy) * 0.55)
    vf.set(detail(TUNIC_PLAIN, "cloth"), "cloth", v_neck)
    edge = (np.abs(ox - 16) < 0.6) & (oy >= 10)
    vf.set(flat(T, T, 0.38), "leather", edge)
    vf.set(flat(T, T, 0.45), "leather", (np.abs(np.abs(ox - 16) - (10 - oy) * 0.55) < 0.6) & (oy < 10))
    for ty in (13, 18, 23, 28):
        vf.set(flat(T, T, 0.9), "wood", (np.abs(oy - ty) < 0.8) & (np.abs(ox - 16) < 1.6))
    vf.set(flat(T, T, 0.5), "leather", (ox < 1.2) | (ox >= 30.8))      # armhole seams
    add(vf)

    # Coat: heavy wool in the side's colour (darker than the tunic), a collar,
    # opening down the front with toggles, a belt; long skirts and sleeves.
    def coat(h, w):
        return wool(h, w) * 0.78

    cf = Tile("coat_front", T, T).set(coat(T, T), "cloth")
    cf.set(coat(T, T) * 0.7, "cloth", (oy < 3) & (np.abs(ox - 16) < 9))          # collar
    cf.set(flat(T, T, 0.3), "cloth", (np.abs(ox - 16) < 0.5) & (oy >= 2))          # the opening
    for ty in (6, 11, 16, 21):
        cf.set(flat(T, T, 0.85), "leather", (np.abs(oy - ty) < 0.7) & (np.abs(ox - 16) < 2.2))
    cf.set(leather_detail(T, T) * 0.75, "leather", oy >= 28.5)
    add(cf)
    cb = Tile("coat_back", T, T).set(coat(T, T) * (1 + folds(T, T, k=0.4))[..., None], "cloth")
    cb.set(coat(T, T) * 0.7, "cloth", oy < 2.5)
    cb.set(leather_detail(T, T) * 0.75, "leather", oy >= 28.5)
    add(cb)
    LW, LH = 64, 48
    ly, lx = old(LH, LW, 32, 32)
    belt = (ly >= 1) & (ly < 5)
    buckle = belt & (lx >= 14) & (lx < 18)
    for suffix in ("", "_back"):
        t = Tile("coat_lower" + suffix, LW, LH).set(coat(LH, LW) * (1 + folds(LH, LW, k=0.6, amount=0.09))[..., None], "cloth")
        t.set(leather_detail(LH, LW) * 0.75, "leather", belt)
        if not suffix:
            t.set(flat(LH, LW, 0.25), "cloth", (np.abs(lx - 16) < 0.6) & (ly >= 5))   # split skirt
            t.set(flat(LH, LW, 0.9), "metal", buckle, rough=0.6)
        else:
            t.set(flat(LH, LW, 0.3), "cloth", (np.abs(lx - 16) < 0.5) & (ly >= 18))   # riding slit
        t.set(coat(LH, LW) * 0.65, "cloth", ly >= 30.5)                                  # hem
        add(t)

    # Bare chest: skin with the shading of the chest and belly.
    sk = Tile("skin_front", T, T).set(skin_detail(T, T), "skin")
    pecs = (((ox - 10) ** 2 / 40 + (oy - 8) ** 2 / 12 <= 1) | ((ox - 22) ** 2 / 40 + (oy - 8) ** 2 / 12 <= 1))
    sk.set(skin_detail(T, T) * 1.03, "skin", pecs)
    under = (np.abs(oy - 11.5) < 0.6) & (np.abs(ox - 16) > 1.5) & (np.abs(ox - 16) < 9)
    sk.set(skin_detail(T, T) * 0.92, "skin", under)
    sk.set(skin_detail(T, T) * 0.95, "skin", (np.abs(ox - 16) < 0.5) & (oy > 4) & (oy < 24))
    for cx in (10, 22):
        sk.set(skin_detail(T, T) * 0.8, "skin", (ox - cx) ** 2 + (oy - 9.5) ** 2 < 0.5)
    sk.set(skin_detail(T, T) * 0.94, "skin", ((np.abs(oy - 16.5) < 0.4) | (np.abs(oy - 21) < 0.4)) & (np.abs(ox - 16) > 1) & (np.abs(ox - 16) < 5))
    sk.set(skin_detail(T, T) * 0.75, "skin", (ox - 16) ** 2 + (oy - 26) ** 2 < 0.6)     # navel
    add(sk)

    # Trousers where the tunic doesn't cover them: belt, fly, seat seam.
    leg = detail(TROUSERS[8:8 + LH], "cloth2")
    trousers = np.concatenate([leg, leg[:, ::-1]], axis=1)       # both legs of leg_trousers side by side
    for suffix in ("", "_back"):
        t = Tile("trousers_lower" + suffix, LW, LH).set(trousers, "cloth2")
        t.set(leather_detail(LH, LW) * 0.8, "leather", belt)
        if not suffix:
            t.set(flat(LH, LW, 0.9), "metal", buckle, rough=0.6)
            t.set(trousers * 0.75, "cloth2", (np.abs(lx - 16) < 0.5) & (ly >= 5) & (ly < 22))
        else:
            t.set(trousers * 0.75, "cloth2", (np.abs(lx - 16) < 0.5) & (ly >= 5))
        add(t)

    # Braies: loose linen drawers tied at the waist.
    br = Tile("braies_lower", LW, LH, "none").set(linen(LH, LW) * (1 + folds(LH, LW, k=0.9, amount=0.08))[..., None], "none")
    br.set(linen(LH, LW) * 0.72, "none", (ly >= 1) & (ly < 3))
    br.set(linen(LH, LW) * 0.6, "none", (np.abs(lx - 16) < 2.5) & (ly >= 3) & (ly < 9) & (np.abs(lx - 16 - (ly - 3) * 0.25) < 0.5))
    add(br)
    # Loincloth: a linen band round the hips and a flap in front, skin below.
    lc = Tile("loincloth_lower", LW, LH).set(skin_detail(LH, LW), "skin")
    band = ly < 9
    flap = (np.abs(lx - 16) < 5.5 - ly * 0.06) & (ly < 24)
    lc.set(linen(LH, LW) * (1 + folds(LH, LW, k=1.1, amount=0.07))[..., None], "none", band | flap)
    lc.set(linen(LH, LW) * 0.7, "none", (ly >= 8) & (ly < 9) & ~flap)
    lc.set(skin_detail(LH, LW) * 0.8, "skin", (ly >= 9) & (ly < 10) & ~flap)
    add(lc)

    # Limbs (top of the tile = towards the body).
    W, H = 32, 64
    ay, ax = old(H, W, 32, 16)
    add(Tile("sleeve_shirt", W, H, "none").set(linen(H, W) * (1 + folds(H, W, along="x", k=1.2))[..., None], "none"))
    sc = Tile("sleeve_coat", W, H).set(coat(H, W) * (1 + folds(H, W, along="x", k=1.0))[..., None], "cloth")
    sc.set(coat(H, W) * 0.62, "cloth", ay >= 28)                                        # cuff
    add(sc)
    lb = Tile("leg_braies", W, H, "none").set(linen(H, W) * (1 + folds(H, W, along="x", k=1.3, amount=0.08))[..., None], "none")
    lb.set(linen(H, W) * 0.65, "none", (ay >= 27) & (ay < 28.5))                       # tie below the knee
    lb.set(skin_detail(H, W), "skin", ay >= 28.5)
    add(lb)
    hairs = (rng.random((H, W)) > 0.93) * 0.1
    add(Tile("leg_skin", W, H).set(gray(0.9 + 0.06 * fbm(H, W, 2, 2) + speckle(H, W, 0.025) - hairs), "skin"))
    ll = Tile("leg_leather", W, H).set(leather_detail(H, W), "leather")
    ll.set(flat(H, W, 0.42), "leather", (np.abs(ax - 3) < 0.4) & (np.floor(ay) % 2 == 0))   # stitched seam
    add(ll)
    sl = Tile("shin_leather", W, H).set(leather_detail(H, W), "leather")
    lace = (np.abs(np.abs(ax - 8) - np.abs((ay % 4) - 2) * 1.2) < 0.5) & (np.abs(ax - 8) < 3)
    sl.set(flat(H, W, 0.35), "leather", lace)
    add(sl)
    sb = Tile("shin_boot", W, H).set(leather_detail(H, W) * 0.95, "leather")
    sb.set(leather_detail(H, W) * 0.62, "leather", ay < 3)                               # turned-down top
    sb.set(leather_detail(H, W) * 0.8, "leather", (np.floor(ay) % 7 == 5) & (ay > 4))     # creases
    add(sb)

    n = 32
    hy, hx = old(n, n, 16, 16)
    g = Tile("hand_glove", n, n).set(leather_detail(n, n), "leather")
    g.set(flat(n, n, 0.45), "leather", (hy >= 11) & (hy < 11.5) & (np.floor(hx) % 4 != 3))
    g.set(leather_detail(n, n) * 0.7, "leather", hy < 2.5)                               # cuff
    add(g)
    m = Tile("hand_mitten", n, n).set(wool(n, n), "cloth2")
    m.set(wool(n, n) * 0.7, "cloth2", (hy < 3) & (np.floor(hx) % 2 == 0))               # ribbed cuff
    add(m)
    so = Tile("foot_sock", n, n).set(wool(n, n) * (1 - 0.08 * (np.floor(hy) % 2 == 0))[..., None], "cloth2")
    add(so)
    sh = Tile("shoe", n, n).set(leather_detail(n, n) * 0.85, "leather")
    sh.set(skin_detail(n, n) * 0.9, "skin", hy < 2)                                     # ankle shows above the shoe
    sh.set(flat(n, n, 0.3), "leather", (hy >= 4) & (hy < 4.8))                         # strap
    sh.set(flat(n, n, 0.9), "metal", (hy >= 3.6) & (hy < 5.2) & (hx >= 11) & (hx < 13), rough=0.6)
    add(sh)
    sa = Tile("sandal", n, n).set(skin_detail(n, n) * 0.92, "skin")
    straps = (np.abs(((hx + hy) % 6) - 3) < 0.7) | (np.abs(((hx - hy) % 6) - 3) < 0.7)
    sa.set(leather_detail(n, n) * 0.8, "leather", straps & (hy > 2) & (hy < 13))
    sa.set(leather_detail(n, n) * 0.6, "leather", hy >= 13)                             # sole edge
    add(sa)
    add(Tile("foot_mail", n, n).set(mail_detail(n, n), "metal", rough=0.7))
    add(Tile("neck_hood", n, n).set(wool(n, n), "cloth2"))

    # Hood (cloth2 wool) and turban (linen wrapped in the side's colour).
    face = next(t for t in TILES if t.name == "face_plain")
    beard = next(t for t in TILES if t.name == "face_beard")
    hy, hx = old(FH, FW, 40, 32)

    def hood_over(src, name):
        t = src.copy(name)
        opening = ((hx - 16) / 11.5) ** 2 + ((hy - 21.5) / 13.5) ** 2
        t.set(wool(FH, FW) * (1 + folds(FH, FW, k=0.8))[..., None], "cloth2", opening > 1)
        t.set(wool(FH, FW) * 0.72, "cloth2", (opening > 1) & (opening <= 1.22))
        return t

    def turban_over(src, name):
        t = src.copy(name)
        wrap = hy < 13
        bands = np.abs(((hx * 0.5 + hy) % 4) - 2) < 0.5
        t.set(cloth_detail(FH, FW) * 1.08, "cloth", wrap)
        t.set(cloth_detail(FH, FW) * 0.8, "cloth", wrap & bands)
        t.set(cloth_detail(FH, FW) * 0.7, "cloth", (hy >= 12) & (hy < 13))
        return t

    add(hood_over(face, "face_hood"))
    add(hood_over(beard, "face_hood_beard"))
    add(turban_over(face, "face_turban"))
    add(turban_over(beard, "face_turban_beard"))

    py, px = old(PH, PW, 40, 32)
    t = Tile("side_hood", PW, PH).set(wool(PH, PW) * (1 + folds(PH, PW, k=0.8))[..., None], "cloth2")
    cheek = (px >= 26) & (py >= 10) & (py < 34)
    t.set(skin_detail(PH, PW), "skin", cheek)
    t.set(wool(PH, PW) * 0.55, "cloth2", ~cheek & (px >= 24.5) & (py >= 9) & (py < 35))
    add(t)
    side = next(x for x in TILES if x.name == "side_plain").copy("side_turban")
    bands = np.abs(((px * 0.5 + py) % 4) - 2) < 0.5
    side.set(cloth_detail(PH, PW) * 1.08, "cloth", py < 16)
    side.set(cloth_detail(PH, PW) * 0.8, "cloth", (py < 16) & bands)
    add(side)

    bk = Tile("back_hood", FW, FH).set(wool(FH, FW) * (1 + folds(FH, FW, k=0.6))[..., None], "cloth2")
    bk.set(wool(FH, FW) * 0.7, "cloth2", np.abs(hx - 16) < 0.5)                          # seam
    add(bk)
    bt = next(x for x in TILES if x.name == "back_plain").copy("back_turban")
    bands = np.abs(((hx * 0.5 + hy) % 4) - 2) < 0.5
    bt.set(cloth_detail(FH, FW) * 1.08, "cloth", hy < 17)
    bt.set(cloth_detail(FH, FW) * 0.8, "cloth", (hy < 17) & bands)
    bt.set(cloth_detail(FH, FW) * 0.95, "cloth", (hy >= 15) & (hy < 27) & (np.abs(hx - 16) < 2.5))   # loose end
    add(bt)
    ty, tx = old(FH, FW, 32, 32)
    tp = Tile("top_hood", FW, FH).set(wool(FH, FW), "cloth2")
    tp.set(wool(FH, FW) * 0.7, "cloth2", np.abs(tx - 16) < 0.5)
    add(tp)
    r = np.sqrt((tx - 16) ** 2 + (ty - 16) ** 2)
    ang = np.arctan2(ty - 16, tx - 16)
    spiral = np.abs(((r + ang * 1.3) % 4) - 2) < 0.6
    tt = Tile("top_turban", FW, FH).set(cloth_detail(FH, FW) * 1.08, "cloth")
    tt.set(cloth_detail(FH, FW) * 0.8, "cloth", spiral)
    add(tt)


TOGA = np.array([0.90, 0.88, 0.81])      # bleached wool of a toga (not tinted)


def hanging_tiles():
    """Hanging cloth (16 December 2026): cloaks, capes, robes, dresses,
    togas and skirts. Their solids are made of `drape` (the side's colour),
    `drape_skirt` (cloth2, like trousers) and `toga_drape` (white wool with a
    border in the side's colour), lined with `lining`. The toga's chest has
    the fold that goes over the shoulder. Robes and dresses wear the coat's
    and the tunic's fields on the chest and arms."""
    W, H = 32, 64
    ay, _ = old(H, W, 32, 16)

    def drape(group, base, name, k=0.9):
        t = Tile(name, W, H).set(base * (1 + folds(H, W, k=k, amount=0.13))[..., None], group)
        t.set(base * 0.62, group, ay >= 29)                                  # hem band
        t.set(base * 1.08, group, (ay >= 28) & (ay < 28.6))                  # its stitched edge
        return add(t)

    drape("cloth", wool(H, W) * 0.82, "drape")
    drape("cloth2", wool(H, W) * 0.85, "drape_skirt", k=1.1)
    tg = Tile("toga_drape", W, H, "none").set(gray(0.92 + 0.05 * fbm(H, W, 3, 2)) * TOGA
                                             * (1 + folds(H, W, k=0.8, amount=0.1))[..., None], "none")
    tg.set(wool(H, W) * 0.8, "cloth", (ay >= 28.5) & (ay < 30.5))            # the border
    add(tg)
    n = 32
    add(Tile("lining", n, n).set(wool(n, n) * 0.5, "cloth"))

    # The toga's chest: the cloth comes over the left shoulder and runs down
    # across the chest to the right hip, in folds, edged with the border.
    T = 64
    oy, ox = old(T, T, 32, 32)
    base = gray(0.92 + 0.05 * fbm(T, T, 3, 2)) * TOGA
    tf = Tile("toga_front", T, T, "none").set(base * (1 + folds(T, T, k=0.6, amount=0.07))[..., None], "none")
    d = (ox - 26) + oy * 0.62               # 0 along the fold's upper edge
    sash = (d < 0) & (d > -13)
    tf.set(base * (1 + 0.12 * np.sin(d * 1.3))[..., None], "none", sash)
    tf.set(wool(T, T) * 0.8, "cloth", (d <= 0) & (d > -1.6))                  # border along the fold
    tf.set(base * 0.8, "none", (d <= -13) & (d > -13.8))                     # shadow under it
    tf.set(skin_detail(T, T), "skin", (oy < 4) & (np.abs(ox - 12) < 6 - oy))   # the neck opening
    add(tf)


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

def padded(t):
    return t.w + 2 * MARGIN, t.h + 2 * MARGIN


def pack(tiles, width, height):
    """Shelf packing: tallest fields first, left to right, row by row. Every
    field with its margin starts on a multiple of ALIGN pixels."""
    order = sorted(tiles, key=lambda t: (-padded(t)[1], -padded(t)[0], t.name))
    x = y = shelf_h = 0
    place = {}
    for t in order:
        w, h = padded(t)
        if w % ALIGN or h % ALIGN:
            raise ValueError(f"Unaligned atlas tile {t.name}")
        if x + w > width:
            x = 0
            y += shelf_h
            shelf_h = 0
        place[t.name] = (x, y)
        x += w
        shelf_h = max(shelf_h, h)
    if y + shelf_h > height:
        raise ValueError(f"Atlas needs {y + shelf_h} rows, only {height} available")
    return place, y + shelf_h


# The orders pack_tight tries, first that fits wins: tallest first, then
# largest first, then longest side first.
PACK_ORDERS = [
    lambda t: (-padded(t)[1], -padded(t)[0], t.name),
    lambda t: (-padded(t)[0] * padded(t)[1], t.name),
    lambda t: (-max(padded(t)), -padded(t)[0] * padded(t)[1], t.name),
]


def pack_tight(tiles, width, height):
    """Packs closer than pack(): big fields first, each at the highest,
    then leftmost, free place where it fits (on a grid of ALIGN pixels, so
    every field with its margin still starts on a multiple of ALIGN). The
    big atlas needs it since the clothes were added. Tries the orders of
    PACK_ORDERS until one fits."""
    for key in PACK_ORDERS:
        got = _pack_grid(tiles, width, height, key)
        if got is not None:
            return got
    raise ValueError(f"No room in the {width} x {height} atlas for {len(tiles)} tiles")


def _pack_grid(tiles, width, height, key):
    gw, gh = width // ALIGN, height // ALIGN
    free = np.ones((gh, gw), dtype=bool)
    order = sorted(tiles, key=key)
    place = {}
    used = 0
    for t in order:
        w, h = padded(t)
        if w % ALIGN or h % ALIGN:
            raise ValueError(f"Unaligned atlas tile {t.name}")
        cw, ch = w // ALIGN, h // ALIGN
        # Summed-area table: how many free cells each candidate rectangle has.
        sat = np.zeros((gh + 1, gw + 1), dtype=np.int32)
        sat[1:, 1:] = free.astype(np.int32).cumsum(0).cumsum(1)
        fits = (sat[ch:, cw:] - sat[:-ch, cw:] - sat[ch:, :-cw] + sat[:-ch, :-cw]) == cw * ch
        spots = np.argwhere(fits)
        if spots.size == 0:
            return None
        gy, gx = spots[0]
        free[gy:gy + ch, gx:gx + cw] = False
        place[t.name] = (int(gx) * ALIGN, int(gy) * ALIGN)
        used = max(used, (gy + ch) * ALIGN)
    return place, used


def edge_pad(a):
    """The field with MARGIN pixels of its own edge repeated round it."""
    pad = ((MARGIN, MARGIN), (MARGIN, MARGIN)) + ((0, 0),) * (a.ndim - 2)
    return np.pad(a, pad, mode="edge")


def draw_atlas(tiles, place, w, h):
    """Colour (0..1), group index and roughness / metallic / tint (0..1)."""
    albedo = np.zeros((h, w, 3))
    albedo[...] = np.array([1.0, 0.0, 1.0])          # unused space: magenta, easy to spot
    grp = np.zeros((h, w), dtype=int)
    props = np.zeros((h, w, 3))
    props[..., 0] = 1.0
    for t in tiles:
        x, y = place[t.name]
        pw, ph = padded(t)
        albedo[y:y + ph, x:x + pw] = edge_pad(posterize(t.rgb, 32))
        grp[y:y + ph, x:x + pw] = edge_pad(t.grp)
        props[y:y + ph, x:x + pw] = edge_pad(np.stack([t.rough, t.metal, t.tint], axis=-1))
    return albedo, grp, props


def to8(a):
    return (np.clip(a, 0, 1) * 255).round().astype(np.uint8)


def mask_levels(grp, props):
    """Every mip level of the mask, from the full size down to 1 x 1. Each
    pixel of level k covers 2^k x 2^k pixels of the full mask: its group is
    the one most of them have (ties: the lower index), the rest the average."""
    h, w = grp.shape
    onehot = np.stack([grp == g for g in range(len(GROUPS))], axis=-1).astype(np.int32)
    levels = []
    k = 0
    while True:
        b = 2 ** k
        lh, lw = max(h // b, 1), max(w // b, 1)
        bh, bw = h // lh, w // lw
        counts = onehot.reshape(lh, bh, lw, bw, -1).sum(axis=(1, 3))
        g = counts.argmax(axis=-1)
        p = props.reshape(lh, bh, lw, bw, 3).mean(axis=(1, 3))
        m = np.zeros((lh, lw, 4), np.uint8)
        m[..., 0] = (g * MASK_STEP).astype(np.uint8)
        m[..., 1:] = to8(p)
        levels.append(m)
        if lh == 1 and lw == 1:
            break
        k += 1
    return levels


def write_atlas():
    place, used = pack_tight(TILES, ATLAS_W, ATLAS_H)
    albedo, grp, props = draw_atlas(TILES, place, ATLAS_W, ATLAS_H)
    rgba = np.concatenate([to8(albedo), np.full((ATLAS_H, ATLAS_W, 1), 255, np.uint8)], axis=-1)
    Image.fromarray(rgba, "RGBA").save(TEX / "fighter_albedo.png")
    levels = mask_levels(grp, props)
    Image.fromarray(levels[0], "RGBA").save(TEX / "fighter_mask.png")
    # Smaller copies stacked from the top, left-aligned: 512 x 256, 256 x 128, ...
    stack = np.zeros((ATLAS_H, ATLAS_W // 2, 4), np.uint8)
    y = 0
    for m in levels[1:]:
        if y + m.shape[0] > stack.shape[0]:
            raise ValueError("Mask mip levels exceed the atlas height")
        stack[y:y + m.shape[0], :m.shape[1]] = m
        y += m.shape[0]
    Image.fromarray(stack, "RGBA").save(TEX / "fighter_mask_mips.png")

    lines = [
        "class_name AtlasLayout",
        "extends RefCounted",
        "## Where every field sits on art/textures/fighter_albedo.png (and fighter_mask.png).",
        "## GENERATED by tools/make_textures.py: run that script instead of editing this file.",
        "## Each rectangle is the field itself; round it are %d pixels that repeat" % MARGIN,
        "## its edge, so the smaller copies of the atlas (mip levels) never mix two fields.",
        "",
        "const SIZE := Vector2i(%d, %d)" % (ATLAS_W, ATLAS_H),
        "const MARGIN := %d" % MARGIN,
        "",
        "## Colour groups in fighter_mask.png (red = index * %d)." % MASK_STEP,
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
        lines.append(LAYOUT_RECT % (t.name, x + MARGIN, y + MARGIN, t.w, t.h))
    lines += ["}", ""]
    LAYOUT_GD.write_text("\n".join(lines))
    area = sum(padded(t)[0] * padded(t)[1] for t in TILES)
    print("atlas %d x %d, %d fields, rows used %d, %.0f%% of the sheet" % (
        ATLAS_W, ATLAS_H, len(TILES), used, 100.0 * area / (ATLAS_W * ATLAS_H)))
    return albedo, levels


def write_small():
    """The small atlas: cut faces at the top, then the marks (32 x 32 each)."""
    place, used = pack(SMALL, SMALL_W, SMALL_H)
    albedo, grp, _ = draw_atlas(SMALL, place, SMALL_W, SMALL_H)
    sheet = np.zeros((SMALL_H, SMALL_W, 4), np.uint8)
    taken = np.zeros((SMALL_H, SMALL_W), dtype=bool)
    for t in SMALL:
        x, y = place[t.name]
        pw, ph = padded(t)
        taken[y:y + ph, x:x + pw] = True
    sheet[..., :3] = to8(albedo)
    sheet[..., 3] = np.where(taken, 255 - grp * SMALL_STEP, 0).astype(np.uint8)
    sheet[~taken, :3] = 0
    # Marks: drawn at 16 x 16 (make_wounds.py), stored twice as big, 8 a row.
    tile = make_wounds.N * 2
    y0 = (used + ALIGN - 1) // ALIGN * ALIGN
    if y0 + ((len(make_wounds.ORDER) + 7) // 8) * tile > SMALL_H:
        raise ValueError("Marks exceed the small atlas height")
    marks = {}
    for k, name in enumerate(make_wounds.ORDER):
        img = make_wounds.DRAW[name]()
        big = img.repeat(2, axis=0).repeat(2, axis=1)
        x = (k % 8) * tile
        y = y0 + (k // 8) * tile
        sheet[y:y + tile, x:x + tile] = big
        marks[name] = (x, y)
    Image.fromarray(sheet, "RGBA").save(TEX / "wounds.png")

    lines = [
        "class_name WoundLayout",
        "extends RefCounted",
        "## Where each field sits on art/textures/wounds.png, the small atlas (written by",
        "## tools/make_textures.py, the marks drawn by tools/make_wounds.py).",
        "",
        "const SIZE := Vector2i(%d, %d)" % (SMALL_W, SMALL_H),
        "",
        "## Marks: wounds on the body, damage on gear. See-through round the mark.",
        "const TILES := {",
    ]
    for name in make_wounds.ORDER:
        x, y = marks[name]
        lines.append(LAYOUT_RECT % (name, x, y, tile, tile))
    lines += [
        "}",
        "",
        "## Cut-through faces (cross-sections), with a %d-pixel repeated edge round each." % MARGIN,
        "## Their alpha says which colour group tints them: 255 - group index * %d." % SMALL_STEP,
        "const CAPS := {",
    ]
    for t in sorted(SMALL, key=lambda t: t.name):
        x, y = place[t.name]
        lines.append(LAYOUT_RECT % (t.name, x + MARGIN, y + MARGIN, t.w, t.h))
    lines += ["}", ""]
    SMALL_GD.write_text("\n".join(lines))
    print("small atlas %d x %d: %d cut faces, %d marks" % (SMALL_W, SMALL_H, len(SMALL), len(marks)))


def field_textures():
    """Step 3 battlefield: grass, trampled earth, rock, bark, leaves, far hills.
    Runs last, so the textures above come out exactly as before."""
    s = 64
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


def main():
    TEX.mkdir(parents=True, exist_ok=True)
    head_tiles()
    body_tiles()
    gear_tiles()
    prop_tiles()
    small_tiles()
    # The clothes use random numbers too: draw them from a copy, so the
    # small atlas and the blend map below come out as before.
    saved = rng.bit_generator.state
    clothing_tiles()
    hanging_tiles()
    rng.bit_generator.state = saved
    write_atlas()
    write_small()
    rng.bit_generator.state = ARENA_RNG_STATE
    arena_textures()
    field_textures()
    print("done")


if __name__ == "__main__":
    main()
