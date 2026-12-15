#!/usr/bin/env python3
"""Draws the marks: wounds on the body and damage on armour (stage 2 of the
target 3D model). Each mark is drawn at 16 x 16 pixels, transparent around
the mark.

Since stage 3 the marks share the small atlas (art/textures/wounds.png,
256 x 256) with the cut-through faces, and tools/make_textures.py puts that
sheet together (it stores every mark at 32 x 32 and writes
data/wound_layout.gd). Running this file runs make_textures.py:

    python tools/make_wounds.py        (needs Python 3 with numpy and Pillow)
"""
import numpy as np

N = 16          # pixels per mark
ORDER = ["graze", "cut", "gash", "stab",
         "bruise", "stump", "dent", "hole",
         "scratch", "rings", "slash", "score",
         "crack", "socket", "blood", "bone"]

rng = np.random.default_rng(1729)

BLOOD = (120, 12, 10)
BLOOD_LIGHT = (170, 28, 22)
BLOOD_DARK = (60, 4, 4)
FLESH = (190, 80, 70)
FLESH_LIGHT = (225, 140, 125)
BONE = (230, 222, 196)
BRUISE = (82, 48, 96)
BRUISE_LIGHT = (118, 72, 120)
DARK = (28, 26, 30)
GREY = (70, 70, 76)
LIGHT = (215, 215, 220)
CLOTH_DARK = (40, 30, 26)
CLOTH_EDGE = (150, 132, 110)


def blank():
    return np.zeros((N, N, 4), np.uint8)


def put(img, x, y, c, a=255):
    if 0 <= x < N and 0 <= y < N:
        img[y, x, :3] = c
        img[y, x, 3] = a


def line(img, x0, y0, x1, y1, c, width=1):
    steps = int(max(abs(x1 - x0), abs(y1 - y0)) * 2) + 1
    for i in range(steps + 1):
        t = i / steps
        x = x0 + (x1 - x0) * t
        y = y0 + (y1 - y0) * t
        for dx in range(width):
            put(img, int(round(x)) + dx, int(round(y)), c)


def disk(img, cx, cy, rx, ry, c, jitter=0.0):
    for y in range(N):
        for x in range(N):
            d = ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2
            if d <= 1.0 + jitter * (rng.random() - 0.5):
                put(img, x, y, c)


def drips(img, xs, y0, c, longest=4):
    for x in xs:
        for k in range(int(rng.integers(1, longest + 1))):
            put(img, x, y0 + k, c)


def graze():
    img = blank()
    for k in range(3):
        y = 5 + k * 3
        line(img, 3 + k, y + 2, 12 + k, y - 1, BLOOD_LIGHT)
        put(img, 7 + k, y + 1, BLOOD)
    return img


def cut():
    img = blank()
    line(img, 2, 11, 13, 4, BLOOD_LIGHT, 2)
    line(img, 3, 11, 12, 5, BLOOD_DARK)
    drips(img, [5, 8, 11], 10, BLOOD, 4)
    return img


def gash():
    img = blank()
    for t in np.linspace(0, 1, 30):
        x = 2 + 11 * t
        y = 12 - 8 * t
        w = 1.0 + 1.8 * np.sin(np.pi * t)
        disk(img, x, y, w + 0.6, w + 0.6, BLOOD_LIGHT)
    for t in np.linspace(0, 1, 30):
        x = 2 + 11 * t
        y = 12 - 8 * t
        w = 0.4 + 1.2 * np.sin(np.pi * t)
        disk(img, x, y, w, w, BLOOD_DARK)
    drips(img, [4, 7, 9, 12], 11, BLOOD, 4)
    return img


def stab():
    img = blank()
    disk(img, 8, 7, 3.2, 2.4, BLOOD_LIGHT)
    disk(img, 8, 7, 1.8, 1.2, BLOOD_DARK)
    drips(img, [7, 9], 9, BLOOD, 6)
    return img


def bruise():
    img = blank()
    disk(img, 8, 8, 6.5, 5.0, BRUISE_LIGHT, jitter=0.6)
    disk(img, 8, 8, 4.0, 3.0, BRUISE, jitter=0.5)
    # Thin it out at the edge (dither), so it reads as a stain.
    for y in range(N):
        for x in range(N):
            if img[y, x, 3] and (x + y) % 2 == 0 and ((x - 8) ** 2 + (y - 8) ** 2) > 22:
                img[y, x, 3] = 0
    return img


def stump():
    img = blank()
    disk(img, 8, 8, 7.2, 7.2, BLOOD)
    disk(img, 8, 8, 5.6, 5.6, FLESH)
    disk(img, 8, 8, 3.6, 3.6, FLESH_LIGHT, jitter=0.3)
    disk(img, 8.5, 8.5, 1.9, 1.9, BONE)
    return img


def dent():
    img = blank()
    disk(img, 8, 8, 5.5, 4.5, GREY, jitter=0.2)
    disk(img, 9, 9, 4.0, 3.2, (55, 55, 62))
    for x, y in [(4, 5), (5, 4), (6, 4), (7, 3), (8, 3)]:
        put(img, x, y, LIGHT)
    # Only the shading shows: the middle is see-through so the metal stays.
    for y in range(N):
        for x in range(N):
            if img[y, x, 3] and (x + y) % 2 == 1 and tuple(img[y, x, :3]) == GREY:
                img[y, x, 3] = 0
    return img


def hole():
    img = blank()
    disk(img, 8, 8, 5.0, 4.4, LIGHT, jitter=0.8)
    disk(img, 8, 8, 3.6, 3.0, DARK, jitter=0.9)
    disk(img, 8, 8, 2.2, 1.6, (8, 6, 8))
    return img


def scratch():
    img = blank()
    for k in range(4):
        x0 = 2 + int(rng.integers(0, 3))
        y0 = 4 + k * 3
        line(img, x0, y0 + 2, x0 + 9 + int(rng.integers(0, 3)), y0 - 1, LIGHT)
    return img


def rings():
    img = blank()
    disk(img, 8, 8, 5.2, 4.2, DARK, jitter=0.7)
    for y in range(3, 13, 2):
        for x in range(3, 13, 2):
            if img[y, x, 3] and rng.random() < 0.45:
                put(img, x, y, LIGHT)
    return img


def slash():
    img = blank()
    for t in np.linspace(0, 1, 26):
        x = 2 + 12 * t
        y = 11 - 7 * t
        disk(img, x, y, 1.6, 1.6, CLOTH_EDGE, jitter=1.2)
    line(img, 2, 11, 14, 4, CLOTH_DARK, 1)
    line(img, 3, 11, 13, 5, CLOTH_DARK, 1)
    return img


def score():
    img = blank()
    line(img, 2, 10, 13, 5, CLOTH_EDGE, 1)
    line(img, 2, 11, 13, 6, CLOTH_DARK, 1)
    line(img, 4, 13, 10, 10, CLOTH_DARK, 1)
    return img


def crack():
    img = blank()
    pts = [(2, 3), (5, 6), (4, 8), (8, 9), (7, 12), (11, 13), (13, 14)]
    for i in range(1, len(pts)):
        line(img, *pts[i - 1], *pts[i], DARK)
    line(img, 8, 9, 12, 7, DARK)
    return img


def socket():
    img = blank()
    disk(img, 8, 8, 6.0, 4.0, BLOOD)
    disk(img, 8, 8, 4.4, 2.8, BLOOD_DARK)
    disk(img, 8, 8, 2.2, 1.4, (20, 2, 2))
    return img


def blood():
    img = blank()
    disk(img, 8, 7, 5.5, 4.5, BLOOD, jitter=1.0)
    disk(img, 7, 6, 2.5, 2.0, BLOOD_LIGHT, jitter=0.6)
    drips(img, [5, 8, 10], 10, BLOOD, 5)
    return img


def bone():
    img = blank()
    disk(img, 8, 8, 6.4, 6.4, FLESH)
    disk(img, 8, 8, 2.6, 2.6, BONE)
    return img


DRAW = {"graze": graze, "cut": cut, "gash": gash, "stab": stab, "bruise": bruise,
        "stump": stump, "dent": dent, "hole": hole, "scratch": scratch, "rings": rings,
        "slash": slash, "score": score, "crack": crack, "socket": socket, "blood": blood,
        "bone": bone}


def main():
    if __package__:
        from . import make_textures
    else:
        import make_textures
    make_textures.main()


if __name__ == "__main__":
    main()
