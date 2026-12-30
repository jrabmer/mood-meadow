#!/usr/bin/env python3
"""Draw the pixel art sky backgrounds, one per part of the day.

Writes resources/drawables/sky_<n>.png (0 morning, 1 day, 2 evening, 3 night;
same order as THEMES in Device.mc). The art is drawn on a 130 x 130 grid and
enlarged 3 times to the 390 x 390 screen. The Forerunner 745 (240 x 240, 64
colors) gets its own version, a 120 x 120 grid enlarged 2 times, in
resources-fr745/drawables/. The pictures are tracked in git, so this only has
to run again when the drawing changes.
"""
import math
import random
from dataclasses import dataclass
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent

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
DITHER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


@dataclass
class Screen:
    out: Path
    grid: int
    scale: int
    # Per part of the day: sky colors from top to bottom; stars (on
    # FR165 mixed with the theme's background color); cloud and its shade. All positions below are in grid pixels.
    skies: list
    clouds: list
    # Kept free of stars, so the date and the time stay easy to read (x0, y0, x1, y1)
    quiet: list
    # The energy arc (drawEnergyArc in the view), with a little room around it:
    # distance from the center, and start and end in degrees (0 = 3 o'clock, CCW)
    arc: tuple
    # Stars half covered by these look broken: the pills and the badge as boxes,
    # and the round picture as center and radius
    pills: list
    picture: tuple
    # Theme background per part of the day, mixed into the stars
    backgrounds: tuple = ()
    # Only colors the screen has, and at most 4 per sky: that takes 2 bits per
    # pixel, 14 KB, which matters on a watch with 96 KB for the face
    limited: bool = False


FR165 = Screen(
    out=ROOT / "resources" / "drawables",
    grid=130,
    scale=3,
    skies=[
        ((0xFBC3A6, 0xF8D3B4, 0xFCE3C4), 0xFFF6E6, (0xFFF3E6, 0xF9D9C4)),
        ((0xA9DCEB, 0xBCE6DC, 0xBEE3A1), 0xF4FFFF, (0xFFFFFF, 0xDDF1F0)),
        ((0x553C80, 0x6A4C8E, 0x8E5C94), 0xFFD9A0, (0x9A78B8, 0x7F5FA3)),
        ((0x101A40, 0x15224F, 0x25346F), 0xFFF0B8, (0x3C4F90, 0x2C3D77)),
    ],
    clouds=[
        ("cloud", 13, 50), ("small cloud", 103, 31), ("cloud", 106, 41), ("small cloud", 58, 3),
        ("small cloud", 84, 104), ("cloud", 112, 68), ("small cloud", 90, 81),
        ("small cloud", 16, 19), ("cloud", 92, 95), ("small cloud", 100, 16),
    ],
    quiet=[(38, 11, 92, 21), (28, 20, 105, 48)],
    arc=(57, 64, 146, 304),
    pills=[(86, 50, 122, 61), (94, 64, 123, 76), (75, 78, 119, 90), (98, 93, 111, 105)],
    picture=(55.3, 85.3, 39),
    backgrounds=(0xF8D3B4, 0xBEE3A1, 0x6A4C8E, 0x15224F),
)

# Colors: red, green and blue can each be 00, 55, AA or FF.
FR745 = Screen(
    out=ROOT / "resources-fr745" / "drawables",
    grid=120,
    scale=2,
    skies=[
        ((0xFFAAAA, 0xFFFFAA), 0xFFFFFF, (0xFFFFFF, 0xFFFFAA)),
        ((0xAAFFFF, 0xAAFFAA), 0xFFFFFF, (0xFFFFFF, 0xAAAAFF)),
        ((0x5555AA, 0xAA55AA), 0xFFFFAA, (0xAAAAFF, 0xAA55AA)),
        ((0x000055, 0x0000AA), 0xFFFFAA, (0x5555AA, 0x0000AA)),
    ],
    clouds=[
        ("cloud", 11, 43), ("small cloud", 95, 27), ("cloud", 101, 34), ("small cloud", 54, 3),
        ("small cloud", 86, 95), ("cloud", 104, 65),
        ("small cloud", 15, 18), ("small cloud", 92, 15),
    ],
    quiet=[(32, 10, 88, 21), (26, 19, 96, 42)],
    arc=(53, 59, 146, 304),
    pills=[(82, 41, 115, 52), (89, 54, 118, 66), (85, 68, 115, 79), (95, 81, 109, 93)],
    picture=(51, 73, 35),
    limited=True,
)


def rgb(color):
    return color >> 16, color >> 8 & 255, color & 255


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(rgb(a), rgb(b)))


def put(px, screen, name, x, y, colors):
    for j, row in enumerate(SPRITES[name]):
        for i, c in enumerate(row):
            if c in colors and 0 <= x + i < screen.grid and 0 <= y + j < screen.grid:
                px[x + i, y + j] = colors[c]


def is_quiet(screen, x, y, size):
    return any(x < q[2] + 1 and x + size > q[0] - 1 and y < q[3] + 1 and y + size > q[1] - 1 for q in screen.quiet)


def on_arc(screen, name, x, y):
    near, far, start, end = screen.arc
    for j, row in enumerate(SPRITES[name]):
        for i, c in enumerate(row):
            dx, dy = x + i + .5 - screen.grid / 2, y + j + .5 - screen.grid / 2
            if c != "." and near <= math.hypot(dx, dy) <= far \
                    and start <= math.degrees(math.atan2(-dy, dx)) % 360 <= end:
                return True
    return False


def touches_cloud(screen, name, x, y):
    w, h = len(SPRITES[name][0]), len(SPRITES[name])
    return any(x <= cx + len(SPRITES[c][0]) and x + w >= cx and y <= cy + len(SPRITES[c]) and y + h >= cy
               for c, cx, cy in screen.clouds)


def half_covered(screen, name, x, y):
    w, h = len(SPRITES[name][0]), len(SPRITES[name])
    px, py, radius = screen.picture
    return any(x < b[2] and x + w > b[0] and y < b[3] and y + h > b[1] for b in screen.pills) \
        or math.hypot(x + w / 2 - px, y + h / 2 - py) < radius + w / 2


def star_positions(screen, rnd, distance, tries=4000):
    points = []
    for _ in range(tries):
        x, y = rnd.randrange(-3, screen.grid), rnd.randrange(-3, screen.grid)
        if all((x - a) ** 2 + (y - b) ** 2 >= distance ** 2 for a, b in points):
            points.append((x, y))
    return points


def gradient(screen, stops):
    """The sky at grid size, dithered in five steps."""
    top, middle, bottom = stops
    img = Image.new("RGB", (screen.grid, screen.grid))
    px = img.load()
    steps = [rgb(top), mix(top, middle, .5), rgb(middle), mix(middle, bottom, .5), rgb(bottom)]
    for y in range(screen.grid):
        v = y / (screen.grid - 1) * 4
        for x in range(screen.grid):
            up = v - int(v) > (DITHER[y % 4][x % 4] + .5) / 16
            px[x, y] = steps[min(4, int(v) + up)]
    return img


def limited_gradient(screen, stops):
    """The sky at full size from two colors: flat at the top and the bottom,
    with a calm 2 x 2 pattern in between. Finer steps look grainy."""
    top, bottom = (rgb(c) for c in stops)
    size = screen.grid * screen.scale
    img = Image.new("RGB", (size, size), top)
    px = img.load()
    order = ((0, 2), (3, 1))
    for y in range(size):
        # Five zones: 0 to 4 of the 4 pixels in a block have the bottom color
        zone = y * 5 // size
        for x in range(size):
            if order[y % 2][x % 2] < zone:
                px[x, y] = bottom
    return img


def draw(screen, slot):
    stops, star, cloud = screen.skies[slot]
    # Stars and clouds are drawn on a transparent layer over the sky.
    art = Image.new("RGBA", (screen.grid, screen.grid))
    px = art.load()
    rnd = random.Random(8)

    dark = slot >= 2
    if screen.limited:
        main = rgb(star)
    else:
        main = mix(screen.backgrounds[slot], star, .95 if dark else .85)
    colors = {"A": main, "C": main if screen.limited else rgb(0xFFFFFF)}
    for x, y in star_positions(screen, rnd, 9):
        if is_quiet(screen, x, y, 5):
            continue
        k = rnd.random()
        name = "big star" if k < .12 else "star" if k < .35 else "small star" if k < .6 else "dot"
        if slot == 1 or (slot == 0 and k > .35):
            name = "dot"
        if not (touches_cloud(screen, name, x, y) or on_arc(screen, name, x, y)
                or half_covered(screen, name, x, y)):
            put(px, screen, name, x, y, colors)

    for name, x, y in screen.clouds:
        assert not on_arc(screen, name, x, y), (name, x, y)
        put(px, screen, name, x, y, {"A": rgb(cloud[0]), "B": rgb(cloud[1])})

    if screen.limited:
        img = limited_gradient(screen, stops)
        art = art.resize(img.size, Image.NEAREST)
    else:
        img = gradient(screen, stops)
    img.paste(art, mask=art.getchannel("A"))
    count = len(img.getcolors())
    assert count <= (4 if screen.limited else 16), "too many colors"
    img = img.convert("P", palette=Image.ADAPTIVE, colors=count)
    return img.resize((screen.grid * screen.scale,) * 2, Image.NEAREST)


def write_xml(screen, images):
    """Resource list for a limited screen. Naming the colors makes the compiler
    store them in 4 bits per pixel or less instead of 8, which halves the memory
    the sky needs on the watch."""
    lines = ["<!-- Generated by tools/make_sky.py. Do not edit by hand. -->",
             '<drawables xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation='
             '"https://developer.garmin.com/downloads/connect-iq/resources.xsd">']
    for slot, img in enumerate(images):
        lines += [f'    <bitmap id="Sky{slot}" filename="sky_{slot}.png" dithering="none">',
                  '        <palette disableTransparency="true">']
        lines += ["            <color>%02X%02X%02X</color>" % c for _, c in sorted(img.convert("RGB").getcolors())]
        lines += ["        </palette>", "    </bitmap>"]
    lines.append("</drawables>")
    (screen.out / "skies.xml").write_text("\n".join(lines) + "\n", encoding="utf-8")


def main():
    for screen in (FR165, FR745):
        images = [draw(screen, slot) for slot in range(4)]
        for slot, img in enumerate(images):
            out = screen.out / f"sky_{slot}.png"
            out.parent.mkdir(parents=True, exist_ok=True)
            img.save(out, optimize=True)
            print(f"  {out.relative_to(ROOT)}: {len(img.getcolors())} colors, {out.stat().st_size} bytes")
        if screen.limited:
            write_xml(screen, images)


if __name__ == "__main__":
    main()
