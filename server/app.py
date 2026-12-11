"""PictureFace picture server.

Serves picture sets for the watch face as compact JSON. Each set is a folder
in IMAGES_DIR (default /images) holding four pictures named after the Body
Battery moods, in any common format:

    /images/default/energetic.jpg
    /images/default/okay.jpg
    /images/default/tired.jpg
    /images/default/night.jpg

    GET /sets/{set_id}/{mood}.json  -> one picture for the watch
    GET /health                     -> "ok" (not logged when it succeeds)
    GET /                           -> short plain-text note, so browsers and
                                       uptime probes on the bare domain get 200

Each picture is center-cropped to a square, resized to PICTURE_SIZE (96)
pixels, reduced to 16 colors and packed as 4-bit palette indexes:

    { "version": <file mtime>, "w": 96, "h": 96,
      "palette": [0xRRGGBB, ... 16 colors], "data": "<base64>" }

About 6.3 KB per picture, which stays under the watch's ~8 KB limit for data
coming out of a background download. Results are cached until the file changes.
"""
import base64
import logging
import os
import re
from functools import lru_cache
from pathlib import Path

from fastapi import FastAPI, HTTPException, Response
from fastapi.responses import PlainTextResponse
from PIL import Image, ImageOps

IMAGES_DIR = Path(os.environ.get("IMAGES_DIR", "/images"))
PICTURE_SIZE = int(os.environ.get("PICTURE_SIZE", "96"))
MOODS = ("energetic", "okay", "tired", "night")
EXTENSIONS = (".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp")
SET_ID = re.compile(r"^[A-Za-z0-9_-]{1,64}$")



class QuietHealthCheck(logging.Filter):
    """Drop access-log lines for successful /health calls (the Docker
    HEALTHCHECK hits it every 30 s). Failed checks are still logged."""

    def filter(self, record: logging.LogRecord) -> bool:
        args = record.args
        if isinstance(args, tuple) and len(args) >= 5:
            path, status = str(args[2]).split("?", 1)[0], args[4]
            if path == "/health" and isinstance(status, int) and 200 <= status < 300:
                return False
        return True


logging.getLogger("uvicorn.access").addFilter(QuietHealthCheck())

app = FastAPI(title="PictureFace picture server", docs_url=None, redoc_url=None)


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


@app.get("/sets/{set_id}/{mood}.json")
def picture(set_id: str, mood: str) -> dict:
    if not SET_ID.match(set_id) or mood not in MOODS:
        raise HTTPException(status_code=404, detail="unknown set or picture")
    path = find_picture(set_id, mood)
    return encode(str(path), path.stat().st_mtime, PICTURE_SIZE)


@app.get("/health")
def health() -> str:
    return "ok"


@app.get("/", response_class=PlainTextResponse)
def root() -> str:
    return "PictureFace picture server\n"


@app.get("/favicon.ico", include_in_schema=False)
def favicon() -> Response:
    return Response(status_code=204)
