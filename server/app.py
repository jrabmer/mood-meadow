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
    /admin                          -> upload page behind a password (admin.py),
                                       only when ADMIN_PASSWORD is set

Each picture is center-cropped to a square, resized to PICTURE_SIZE (96)
pixels, reduced to 16 colors and packed as 4-bit palette indexes:

    { "version": <file mtime>, "w": 96, "h": 96,
      "palette": [0xRRGGBB, ... 16 colors], "data": "<base64>" }

About 6.3 KB per picture, which stays under the watch's ~8 KB limit for data
coming out of a background download. Results are cached until the file changes.
"""
import logging

from fastapi import FastAPI, HTTPException, Response
from fastapi.responses import PlainTextResponse

import admin
from pictures import MOODS, PICTURE_SIZE, SET_ID, encode, find_picture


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

app = FastAPI(title="PictureFace picture server", docs_url=None, redoc_url=None, openapi_url=None)
app.include_router(admin.router)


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
