#!/usr/bin/env python3
"""Draw the store images from the default pictures: store/icon_500.png (app icon)
and store/hero_1440x720.png. Sizes from Garmin's brand guidelines for Connect IQ.
Usage: python3 store/make_art.py
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
S = 4  # drawn larger and scaled down, for smooth edges

INK = (58, 42, 42)
BODY = (255, 210, 122)
CHEEK = (255, 154, 168)
SKY = ((24, 34, 84), (70, 84, 150))
MOON = (255, 233, 168)
HILL_BACK = (46, 112, 84)
HILL_FRONT = (62, 142, 90)


def sky(w, h):
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        t = y / h
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(*SKY)))
    return img, d


def hill(d, w, h, base, amp, length, phase, color):
    pts = [(x, base + amp * math.sin(x / length + phase)) for x in range(0, w + 8, 8)]
    d.polygon([(0, h)] + pts + [(w, h)], fill=color)


def moon(img, x, y, r):
    # A crescent cut out with a mask, so the sky's gradient stays untouched
    mask = Image.new("L", img.size, 0)
    d = ImageDraw.Draw(mask)
    d.ellipse([x - r, y - r, x + r, y + r], fill=255)
    d.ellipse([x - r * .45, y - r * 1.2, x + r * 1.55, y + r * .8], fill=0)
    img.paste(MOON, mask=mask)


def creature(d, x, y, r):
    for side in (-1, 1):
        a, b = sorted((x + side * r * .32, x + side * r * .82))
        d.ellipse([a, y - r * 1.32, b, y - r * .45], fill=BODY)
    d.ellipse([x - r, y - r, x + r, y + r], fill=BODY)
    w = max(1, round(r * .06))
    for side in (-1, 1):
        ex = x + side * r * .38
        d.arc([ex - r * .19, y - r * .3, ex + r * .19, y + r * .04], 15, 165, fill=INK, width=w)
        cx = x + side * r * .6
        d.ellipse([cx - r * .15, y + r * .08, cx + r * .15, y + r * .28], fill=CHEEK)
    d.arc([x - r * .13, y + r * .02, x + r * .13, y + r * .24], 15, 165, fill=INK, width=max(1, round(r * .05)))


def zzz(d, x, y, s):
    for i in range(3):
        z = s * (1 + i * .45)
        d.line([(x, y), (x + z, y), (x, y + z), (x + z, y + z)], fill="white", width=round(s * .24), joint="curve")
        x += z * 1.35
        y -= z * 1.85


def stars(d, w, h, count, size, keep_out, seed):
    rnd = random.Random(seed)
    while count:
        x, y = rnd.randrange(w), rnd.randrange(h)
        if any((x - a) ** 2 + (y - b) ** 2 < r * r for a, b, r in keep_out):
            continue
        s = size * rnd.choice((.6, 1, 1.4))
        d.ellipse([x - s, y - s, x + s, y + s], fill=(255, 250, 225))
        count -= 1


def icon():
    n = 500 * S
    img, d = sky(n, n)
    stars(d, n, int(n * .5), 16, 4 * S, [(n * .27, n * .24, n * .2), (n * .5, n * .55, n * .4)], 5)
    moon(img, n * .2, n * .2, n * .11)
    hill(d, n, n, n * .72, n * .04, n * .18, .4, HILL_BACK)
    hill(d, n, n, n * .82, n * .03, n * .2, 2.6, HILL_FRONT)
    creature(d, n * .5, n * .62, n * .25)
    zzz(d, n * .72, n * .33, n * .05)
    img.resize((500, 500), Image.LANCZOS).save(HERE / "icon_500.png", optimize=True)


def hero():
    w, h = 1440 * S, 720 * S
    img, d = sky(w, h)
    stars(d, w, int(h * .6), 60, 3 * S, [(w * .16, h * .25, h * .2), (w * .5, h * .6, h * .34)], 3)
    moon(img, w * .16, h * .25, h * .11)
    hill(d, w, h, h * .70, h * .05, w * .1, .4, HILL_BACK)
    hill(d, w, h, h * .82, h * .04, w * .12, 2.6, HILL_FRONT)
    creature(d, w * .5, h * .64, h * .22)
    zzz(d, w * .6, h * .36, h * .045)
    img.resize((1440, 720), Image.LANCZOS).save(HERE / "hero_1440x720.png", optimize=True)


if __name__ == "__main__":
    icon()
    hero()
