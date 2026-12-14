"""Reading picture sets from IMAGES_DIR and packing them for the watch."""
import base64
import os
import re
from functools import lru_cache
from pathlib import Path

from fastapi import HTTPException
from PIL import Image, ImageOps

IMAGES_DIR = Path(os.environ.get("IMAGES_DIR", "/images"))
PICTURE_SIZE = int(os.environ.get("PICTURE_SIZE", "96"))
MOODS = ("energetic", "okay", "tired", "night")
EXTENSIONS = (".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp")
SET_ID = re.compile(r"^[A-Za-z0-9_-]{1,64}$")


def find_picture(set_id: str, mood: str) -> Path:
    folder = IMAGES_DIR / set_id
    for ext in EXTENSIONS:
        for name in (mood + ext, mood + ext.upper()):
            path = folder / name
            if path.is_file():
                return path
    raise HTTPException(status_code=404, detail="picture not found")


@lru_cache(maxsize=64)
def encode(path: str, mtime: float, size: int) -> dict:
    img = ImageOps.exif_transpose(Image.open(path)).convert("RGB")
    w, h = img.size
    s = min(w, h)
    img = img.crop(((w - s) // 2, (h - s) // 2, (w - s) // 2 + s, (h - s) // 2 + s))
    img = img.resize((size, size), Image.LANCZOS)
    img = img.quantize(colors=16, method=Image.MEDIANCUT, dither=Image.FLOYDSTEINBERG)
    pal = img.getpalette()[: 16 * 3]
    pal += [0] * (16 * 3 - len(pal))
    palette = [(pal[i] << 16) | (pal[i + 1] << 8) | pal[i + 2] for i in range(0, 48, 3)]
    px = list(img.getdata())
    if len(px) % 2:
        px.append(0)
    packed = bytes((px[i] << 4) | px[i + 1] for i in range(0, len(px), 2))
    return {"version": int(mtime), "w": size, "h": size, "palette": palette,
            "data": base64.b64encode(packed).decode("ascii")}
