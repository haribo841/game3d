"""Draws the game icon as pixel art (a bloody sword on a shield) and saves
icon.png (window icon) and icon.ico (the Windows .exe icon).
Needs Python 3 with Pillow:  python tools/make_icon.py"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ART = [
    "................................",
    "................................",
    "....kkkkkkkkkkkkkkkkkkkkkkkk....",
    "...kRRRRRRRRRRRkkBBBBBBBBBBBk...",
    "...kRRRRRRRRRRRkkBBBBBBBBBBBk...",
    "...kRRRRRRRRRRkSSkBBBBBBBBBBk...",
    "...kRRRRRRRRRRkSWkBBBBBBBBBBk...",
    "...kRrRRRRRRRRkSWkBBBBBBBBbBk...",
    "...kRRRRRRRRRRkSWkBBBBBBBBBBk...",
    "...kRRRRRRRRRRkSWkBBBBBBBBBBk...",
    "...kRRRRRRRRRRkSWkBBBBBBBBBBk...",
    "...kRRRRRRRRRRkSWkBBBBBBBBBBk...",
    "...kRRRRRRRRRRkSWkBBBBBBBBBBk...",
    "...kRRRRRRRRRRkdWkBBBBBBBBBBk...",
    "...kRRRRRRRRRRkSdkBBBBBBBBBBk...",
    "....kRRRRRRRRRkdWkBBBBBBBBBk....",
    "....kRRRRRRRRRkSdkBBBBBBBBBk....",
    "....kRRRRRRRRRkdWkBBBBBBBBBk....",
    ".....kRRRRRkkkkkkkkkkkBBBBk.....",
    ".....kRRRRkGGGGGGGGGGGkBBBk.....",
    "......kRRRRkkkkHHkkkkBBBBk......",
    "......kRRRRRRRkHhkBBBBBBBk......",
    ".......kRRRRRRkHhkBBBBBBk.......",
    "........kRRRRRkHhkBBBBBk........",
    ".........kRRRRkHhkBBBBk.........",
    "..........kRRRkHhkBBBk..........",
    "...........kRRkkkkBBk...........",
    "............kRkGGkBk............",
    ".............kkGGkk.............",
    "..............kkkk..............",
    "................................",
    "................................",
]
COL = {
    ".": (0, 0, 0, 0), "k": (20, 14, 10, 255),
    "R": (150, 40, 32, 255), "r": (190, 70, 52, 255),
    "B": (44, 70, 140, 255), "b": (80, 110, 180, 255),
    "S": (150, 150, 160, 255), "W": (225, 225, 232, 255), "d": (165, 25, 20, 255),
    "G": (200, 150, 62, 255), "H": (110, 70, 36, 255), "h": (80, 50, 26, 255),
}


def main():
    img = Image.new("RGBA", (32, 32))
    for y, row in enumerate(ART):
        for x, ch in enumerate(row):
            img.putpixel((x, y), COL[ch])
    big = img.resize((256, 256), Image.NEAREST)
    big.save(ROOT / "icon.png")
    big.save(ROOT / "icon.ico", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("icon.png and icon.ico written")


if __name__ == "__main__":
    main()
