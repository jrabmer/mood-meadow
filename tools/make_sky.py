#!/usr/bin/env python3
"""Draw the pixel art sky backgrounds, one per part of the day.

Writes resources/drawables/sky_<n>.png (0 morning, 1 day, 2 evening, 3 night;
same order as THEMES in PictureFaceView.mc). The art is drawn on a 130 x 130
grid and enlarged 3 times to the 390 x 390 screen. The pictures are tracked in
git, so this only has to run again when the drawing changes.
"""
import random
from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "resources" / "drawables"
GRID = 130
SCALE = 3

# Sky colors from top to bottom; the theme background; stars; cloud and its shade
SKIES = [
    ((0xFBC3A6, 0xF8D3B4, 0xFCE3C4), 0xF8D3B4, 0xFFF6E6, (0xFFF3E6, 0xF9D9C4)),
    ((0xA9DCEB, 0xBCE6DC, 0xBEE3A1), 0xBEE3A1, 0xF4FFFF, (0xFFFFFF, 0xDDF1F0)),
    ((0x553C80, 0x6A4C8E, 0x8E5C94), 0x6A4C8E, 0xFFD9A0, (0x9A78B8, 0x7F5FA3)),
    ((0x101A40, 0x15224F, 0x25346F), 0x15224F, 0xFFF0B8, (0x3C4F90, 0x2C3D77)),
]

# A main color, B shade, C bright center
SPRITES = {
    "cloud": [".....AAAA.......", "...AAAAAAAA.AA..", "..AAAAAAAAAAAAA.", ".AAAAAAAAAAAAAAA",
              "AAAAAAAAAAAAAAAA", "BABBAAABBBAAABB.", ".BB..BBB..BBB..."],
    "small cloud": ["...AAA....", ".AAAAAAA..", "AAAAAAAAAA", "BBAABBBAB."],
    "big star": ["...A...", "...A...", "..AAA..", "AAACAAA", "..AAA..", "...A...", "...A..."],
    "star": ["..A..", "..A..", "AACAA", "..A..", "..A.."],
    "small star": [".A.", "ACA", ".A."],
    "dot": ["A"],
}
CLOUDS = [
    ("cloud", 9, 34), ("small cloud", 101, 31), ("cloud", 106, 41), ("small cloud", 58, 3),
    ("cloud", 93, 113), ("small cloud", 84, 104), ("cloud", 112, 68), ("small cloud", 90, 81),
    ("small cloud", 16, 19), ("cloud", 92, 95), ("cloud", 36, 119), ("small cloud", 100, 16),
    ("cloud", 8, 92),
]
# Kept free of stars, so the date and the time stay easy to read (x0, y0, x1, y1)
QUIET = [(38, 11, 92, 21), (28, 20, 105, 48)]
DITHER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def rgb(color):
    return color >> 16, color >> 8 & 255, color & 255


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(rgb(a), rgb(b)))


def put(px, name, x, y, colors):
    for j, row in enumerate(SPRITES[name]):
        for i, c in enumerate(row):
            if c in colors and 0 <= x + i < GRID and 0 <= y + j < GRID:
                px[x + i, y + j] = colors[c]


def is_quiet(x, y, size):
    return any(x < q[2] + 1 and x + size > q[0] - 1 and y < q[3] + 1 and y + size > q[1] - 1 for q in QUIET)


def star_positions(rnd, distance, tries=4000):
    points = []
    for _ in range(tries):
        x, y = rnd.randrange(-3, GRID), rnd.randrange(-3, GRID)
        if all((x - a) ** 2 + (y - b) ** 2 >= distance ** 2 for a, b in points):
            points.append((x, y))
    return points


def draw(slot):
    (top, middle, bottom), background, star, cloud = SKIES[slot]
    img = Image.new("RGB", (GRID, GRID))
    px = img.load()
    rnd = random.Random(8)

    # Dithered gradient in five steps
    steps = [rgb(top), mix(top, middle, .5), rgb(middle), mix(middle, bottom, .5), rgb(bottom)]
    for y in range(GRID):
        v = y / (GRID - 1) * 4
        for x in range(GRID):
            up = v - int(v) > (DITHER[y % 4][x % 4] + .5) / 16
            px[x, y] = steps[min(4, int(v) + up)]

    dark = slot >= 2
    colors = {"A": mix(background, star, .95 if dark else .85), "C": rgb(0xFFFFFF)}
    for x, y in star_positions(rnd, 9):
        if is_quiet(x, y, 5):
            continue
        k = rnd.random()
        name = "big star" if k < .12 else "star" if k < .35 else "small star" if k < .6 else "dot"
        if slot == 1 or (slot == 0 and k > .35):
            name = "dot"
        put(px, name, x, y, colors)

    for name, x, y in CLOUDS:
        put(px, name, x, y, {"A": rgb(cloud[0]), "B": rgb(cloud[1])})
    return img


def main():
    for slot in range(4):
        img = draw(slot)
        count = len(img.getcolors())
        assert count <= 16, "more than 16 colors"
        out = OUT / f"sky_{slot}.png"
        img = img.convert("P", palette=Image.ADAPTIVE, colors=count)
        img.resize((GRID * SCALE,) * 2, Image.NEAREST).save(out, optimize=True)
        print(f"  {out.name}: {count} colors, {out.stat().st_size} bytes")


if __name__ == "__main__":
    main()
