#!/usr/bin/env python3
"""Draw the 4 simple, original default pictures into assets/source/:
energetic, okay and tired (high / medium / low Body Battery) and night.
The Forerunner 745 has 64 colors (red, green and blue each 00, 55, AA or FF).
For it the same pictures are drawn in flat colors from those, with an outline
around the creature, into assets/source-fr745/. With --fr745 only those are
drawn and assets/source/ is left alone.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 600
OUT = Path(__file__).resolve().parent.parent / "assets" / "source"
OUT_745 = OUT.parent / "source-fr745"


def gradient(top, bottom):
    img = Image.new("RGB", (SIZE, SIZE))
    d = ImageDraw.Draw(img)
    for y in range(SIZE):
        t = y / (SIZE - 1)
        d.line([(0, y), (SIZE, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    return img


def hills(d, color, base, amp, phase):
    import math
    pts = [(0, SIZE)]
    for x in range(0, SIZE + 1, 10):
        pts.append((x, base + amp * math.sin(x / 90 + phase)))
    pts.append((SIZE, SIZE))
    d.polygon(pts, fill=color)


def sleepy_blob(d, cx, cy, r, body, eyes_closed):
    # A round, friendly creature sitting on the hill (original design).
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=body)
    d.ellipse([cx - r * 0.75, cy - r * 1.25, cx - r * 0.35, cy - r * 0.6], fill=body)  # ear
    d.ellipse([cx + r * 0.35, cy - r * 1.25, cx + r * 0.75, cy - r * 0.6], fill=body)  # ear
    ey = cy - r * 0.15
    for ex in (cx - r * 0.35, cx + r * 0.35):
        if eyes_closed:
            d.arc([ex - 14, ey - 8, ex + 14, ey + 12], 200, 340, fill=(40, 30, 30), width=5)
        else:
            d.ellipse([ex - 9, ey - 9, ex + 9, ey + 9], fill=(40, 30, 30))
    d.ellipse([cx - r * 0.65, cy + r * 0.05, cx - r * 0.4, cy + r * 0.25], fill=(255, 160, 170))
    d.ellipse([cx + r * 0.4, cy + r * 0.05, cx + r * 0.65, cy + r * 0.25], fill=(255, 160, 170))


def mood_face(d, cx, cy, r, body, mood):
    """Body Battery variants of the creature: happy, okay, tired."""
    ink = (40, 30, 30)
    lift = -40 if mood == "happy" else (12 if mood == "tired" else 0)
    cy += lift
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=body)
    droop = 0.25 if mood == "tired" else 0.0
    d.ellipse([cx - r * (0.8 + droop), cy - r * (1.25 - droop * 2), cx - r * (0.35 + droop), cy - r * (0.6 - droop)], fill=body)
    d.ellipse([cx + r * (0.35 + droop), cy - r * (1.25 - droop * 2), cx + r * (0.8 + droop), cy - r * (0.6 - droop)], fill=body)
    ey = cy - r * 0.15
    for ex in (cx - r * 0.35, cx + r * 0.35):
        if mood == "happy":   # closed, smiling eyes
            d.arc([ex - 14, ey - 12, ex + 14, ey + 10], 200, 340, fill=ink, width=6)
        elif mood == "tired":  # half-closed eyes
            d.chord([ex - 11, ey - 11, ex + 11, ey + 11], 0, 180, fill=ink)
            d.line([(ex - 13, ey), (ex + 13, ey)], fill=ink, width=4)
        else:
            d.ellipse([ex - 9, ey - 9, ex + 9, ey + 9], fill=ink)
    if mood == "happy":
        d.chord([cx - 22, cy + r * 0.05, cx + 22, cy + r * 0.45], 0, 180, fill=(200, 70, 80))
        for sx, sy in ((cx - r * 1.5, cy - r * 0.9), (cx + r * 1.4, cy - r * 1.1), (cx + r * 1.6, cy + r * 0.1)):
            d.polygon([(sx, sy - 18), (sx + 6, sy - 6), (sx + 18, sy), (sx + 6, sy + 6),
                       (sx, sy + 18), (sx - 6, sy + 6), (sx - 18, sy), (sx - 6, sy - 6)], fill=(255, 255, 255))
    elif mood == "tired":
        d.arc([cx - 14, cy + r * 0.2, cx + 14, cy + r * 0.45], 200, 340, fill=ink, width=4)
        d.ellipse([cx + r * 0.75, cy - r * 0.55, cx + r * 0.95, cy - r * 0.2], fill=(150, 200, 255))
    else:
        d.arc([cx - 14, cy + r * 0.05, cx + 14, cy + r * 0.3], 20, 160, fill=ink, width=4)
    d.ellipse([cx - r * 0.65, cy + r * 0.05, cx - r * 0.4, cy + r * 0.25], fill=(255, 160, 170))
    d.ellipse([cx + r * 0.4, cy + r * 0.05, cx + r * 0.65, cy + r * 0.25], fill=(255, 160, 170))


def mood_scene(name, sky_top, sky_bottom, hill1, hill2, body, mood):
    img = gradient(sky_top, sky_bottom)
    d = ImageDraw.Draw(img)
    hills(d, hill1, 400, 25, 1.0)
    hills(d, hill2, 460, 20, 3.0)
    mood_face(d, 300, 420, 95, body, mood)
    img.save(OUT / f"{name}.png")


def scene(name, sky_top, sky_bottom, orb, orb_pos, hill1, hill2, body, eyes_closed, stars=False):
    img = gradient(sky_top, sky_bottom)
    d = ImageDraw.Draw(img)
    if stars:
        import random
        rnd = random.Random(7)
        for _ in range(60):
            x, y = rnd.randrange(SIZE), rnd.randrange(SIZE // 2)
            s = rnd.choice((2, 3, 4))
            d.ellipse([x, y, x + s, y + s], fill=(255, 255, 230))
    ox, oy, r = orb_pos
    d.ellipse([ox - r, oy - r, ox + r, oy + r], fill=orb)
    if stars:  # crescent moon
        d.ellipse([ox - r + 30, oy - r - 15, ox + r + 30, oy + r - 15], fill=sky_top)
    hills(d, hill1, 390, 25, 0.0)
    hills(d, hill2, 450, 20, 2.0)
    sleepy_blob(d, 300, 420, 85, body, eyes_closed)
    if eyes_closed:
        for i, (zx, zy) in enumerate(((400, 300), (435, 260), (475, 215))):
            s = 16 + i * 8
            d.line([(zx, zy), (zx + s, zy), (zx, zy + s), (zx + s, zy + s)], fill=(255, 255, 255), width=5)
    img.save(OUT / f"{name}.png")


def rgb(color):
    return color >> 16, color >> 8 & 255, color & 255


def flat_scene(name, sky, back_hill, front_hill, body, outline, mood):
    """A picture for the 745. sky: colors of the bands from top to bottom."""
    img = Image.new("RGB", (SIZE, SIZE))
    d = ImageDraw.Draw(img)
    for i, color in enumerate(sky):
        d.rectangle([0, i * 400 // len(sky), SIZE, SIZE], fill=rgb(color))
    ink = rgb(0x000000)
    white = rgb(0xFFFFFF)
    if mood == "night":
        for x, y in ((90, 250), (170, 90), (250, 60), (290, 170), (330, 110), (370, 200), (430, 130), (520, 280)):
            d.rectangle([x, y, x + 7, y + 7], fill=white)
        d.ellipse([95, 95, 205, 205], fill=rgb(0xFFFFAA))
        d.ellipse([135, 80, 245, 190], fill=rgb(sky[0]))
    hills(d, rgb(back_hill), 400, 25, 1.0)
    hills(d, rgb(front_hill), 460, 20, 3.0)

    cx, r = 300, 100
    cy = {"happy": 390, "tired": 430}.get(mood, 420)
    droop = 0.25 if mood == "tired" else 0.0
    for grow, color in ((11, outline), (0, body)):
        for side in (-1, 1):
            a, b = cx + side * r * (0.35 + droop), cx + side * r * (0.8 + droop)
            d.ellipse([min(a, b) - grow, cy - r * (1.25 - droop * 2) - grow,
                       max(a, b) + grow, cy - r * (0.6 - droop) + grow], fill=rgb(color))
        d.ellipse([cx - r - grow, cy - r - grow, cx + r + grow, cy + r + grow], fill=rgb(color))
    ey = cy - 15
    for side in (-1, 1):
        ex = cx + side * 36
        d.ellipse([ex + side * 20 - 13, ey + 18, ex + side * 20 + 13, ey + 38], fill=rgb(0xFF5555))
        if mood == "happy":
            d.arc([ex - 18, ey - 14, ex + 18, ey + 18], 190, 350, fill=ink, width=10)
        elif mood == "tired":
            d.chord([ex - 15, ey - 15, ex + 15, ey + 15], 0, 180, fill=ink)
            d.rectangle([ex - 18, ey - 5, ex + 18, ey + 3], fill=ink)
        elif mood == "night":
            d.rectangle([ex - 17, ey - 4, ex + 17, ey + 4], fill=ink)
        else:
            d.ellipse([ex - 12, ey - 12, ex + 12, ey + 12], fill=ink)
    if mood == "happy":
        d.chord([cx - 26, cy - 2, cx + 26, cy + 48], 0, 180, fill=rgb(0xAA0000))
        for x, y in ((150, 290), (450, 270), (470, 380)):
            d.polygon([(x, y - 27), (x + 9, y - 9), (x + 27, y), (x + 9, y + 9),
                       (x, y + 27), (x - 9, y + 9), (x - 27, y), (x - 9, y - 9)], fill=white)
    elif mood == "tired":
        d.arc([cx - 18, cy + 22, cx + 18, cy + 54], 200, 340, fill=ink, width=9)
        d.ellipse([cx + 68, cy - 68, cx + 94, cy - 26], fill=rgb(0x55AAFF))
    elif mood == "night":
        for x, y, s in ((405, 300, 22), (445, 250, 30), (485, 185, 38)):
            d.line([(x, y), (x + s, y), (x, y + s), (x + s, y + s)], fill=white, width=9)
    else:
        d.arc([cx - 18, cy + 2, cx + 18, cy + 32], 20, 160, fill=ink, width=9)
    img.save(OUT_745 / f"{name}.png", optimize=True)


def main_set():
    OUT.mkdir(parents=True, exist_ok=True)
    scene("4_night", (10, 15, 50), (40, 50, 110), (250, 245, 200), (150, 140, 55),
          (40, 70, 80), (25, 50, 60), (200, 180, 140), eyes_closed=True, stars=True)
    # Body Battery moods, shown during the day
    mood_scene("1_energetic", (255, 200, 90), (255, 245, 190), (130, 200, 90), (90, 170, 70),
               (255, 215, 110), "happy")
    mood_scene("2_okay", (120, 185, 240), (215, 235, 255), (120, 190, 110), (85, 155, 85),
               (250, 210, 130), "okay")
    mood_scene("3_tired", (150, 150, 185), (215, 205, 220), (120, 140, 120), (95, 115, 100),
               (225, 195, 140), "tired")


def main():
    if "--fr745" not in sys.argv[1:]:
        main_set()
    OUT_745.mkdir(parents=True, exist_ok=True)
    flat_scene("1_energetic", (0xFFFF55, 0xFFFFAA), 0xAAFF55, 0x55AA00, 0xFFAA00, 0xAA5500, "happy")
    flat_scene("2_okay", (0x55AAFF, 0xAAFFFF), 0x55FF55, 0x55AA55, 0xFFAA55, 0xAA5500, "okay")
    flat_scene("3_tired", (0xAAAAAA, 0xAAAAFF), 0x55AAAA, 0x555555, 0xFFAA55, 0x550000, "tired")
    flat_scene("4_night", (0x000055, 0x0000AA), 0x005555, 0x005500, 0xFFAA55, 0x550000, "night")
    print(f"Wrote placeholders to {OUT.parent}")


if __name__ == "__main__":
    main()
