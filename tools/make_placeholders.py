#!/usr/bin/env python3
"""Draw 4 simple, original placeholder scenes into assets/source/.

Replace them with your own pictures later. File names containing
morning / day / evening / night are used by the time-of-day mode.
"""
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 600
OUT = Path(__file__).resolve().parent.parent / "assets" / "source"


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


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    scene("1_morning", (255, 190, 140), (255, 235, 200), (255, 230, 120), (120, 330, 70),
          (120, 180, 90), (90, 150, 70), (250, 220, 150), eyes_closed=False)
    scene("2_day", (80, 160, 240), (190, 225, 255), (255, 240, 90), (470, 120, 60),
          (110, 200, 90), (70, 160, 60), (250, 210, 120), eyes_closed=False)
    scene("3_evening", (90, 60, 140), (250, 140, 90), (255, 120, 60), (460, 360, 80),
          (110, 90, 110), (80, 60, 90), (230, 180, 120), eyes_closed=False)
    scene("4_night", (10, 15, 50), (40, 50, 110), (250, 245, 200), (150, 140, 55),
          (40, 70, 80), (25, 50, 60), (200, 180, 140), eyes_closed=True, stars=True)
    print(f"Wrote placeholders to {OUT}")


if __name__ == "__main__":
    main()
