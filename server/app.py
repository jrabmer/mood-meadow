"""PictureFace picture server.

What the watch face needs from a server is described in openapi.json, which
export_openapi.py makes from this file. Change both together.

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
    GET /privacy                    -> privacy page of this server,
                                       only when PRIVACY_CONTACT is set
    /admin                          -> upload page behind a password (admin.py),
                                       only when ADMIN_PASSWORD is set

Each picture is center-cropped to a square, resized to PICTURE_SIZE (96)
pixels, reduced to 16 colors and packed as 4-bit palette indexes:

    { "version": <file mtime>, "w": 96, "h": 96,
      "palette": [0xRRGGBB, ... 16 colors], "data": "<base64>" }

About 6.3 KB per picture, which stays under the watch's ~8 KB limit for data
coming out of a background download. Results are cached until the file changes.
"""
import html
import logging
import os
from pathlib import Path
from typing import Annotated

from fastapi import FastAPI, HTTPException, Path as PathParam, Response
from fastapi.responses import HTMLResponse, PlainTextResponse
from pydantic import BaseModel, Field

import admin
from pictures import MOODS, PICTURE_SIZE, SET_ID, encode, find_picture


class QuietHealthCheck(logging.Filter):
    """Drop access-log lines for successful /health calls (the Docker
    HEALTHCHECK hits it every 30 s). Failed checks are still logged. The
    client's IP address is left out of all lines, as the privacy policy says."""

    def filter(self, record: logging.LogRecord) -> bool:
        args = record.args
        if isinstance(args, tuple) and len(args) >= 5:
            path, status = str(args[2]).split("?", 1)[0], args[4]
            if path == "/health" and isinstance(status, int) and 200 <= status < 300:
                return False
            record.args = ("-",) + args[1:]
        return True


logging.getLogger("uvicorn.access").addFilter(QuietHealthCheck())

DESCRIPTION = """\
What a picture server must answer so that the Mood Meadow watch face can show
your own pictures. Any server that answers this one request works, also a
plain web host with the JSON files stored under these paths.

**In the watch face settings** (Connect IQ app on the phone): set *Pictures* to
*Custom*, *Picture server address* to the address of the server (`https://example.com`,
a path such as `https://example.com/watch` is fine too) and *Picture code* to
the `set_id`.

**What the watch does:** it requests the four pictures one after another, in the
order `energetic`, `okay`, `tired`, `night`, and keeps them. It asks again only
when the server or the code is changed in the settings. To show new
pictures, use a new code. If a picture is missing (404) it starts over after 6 hours,
after any other error after 30 minutes. All four must succeed.

**Requirements:** HTTPS with a certificate that phones trust. No login, no
headers and no cookies are sent, so a `set_id` that is hard to guess is the
only protection the pictures have. Keep each response below about 8 KB.
"""

app = FastAPI(title="Mood Meadow picture server", version="1.0.0", description=DESCRIPTION,
              license_info={"name": "MIT", "identifier": "MIT"},
              docs_url=None, redoc_url=None, openapi_url=None)
app.include_router(admin.router)


class Picture(BaseModel):
    """One square picture with up to 16 colors. The watch enlarges it and cuts it to a circle."""

    version: int = Field(description="Changes when the picture changes, here the file's modification "
                         "time. The watch face ignores it.", examples=[1796987367])
    w: int = Field(gt=0, description="Width in pixels. 96 is recommended.", examples=[96])
    h: int = Field(gt=0, description="Height in pixels, the same as `w`.", examples=[96])
    palette: list[Annotated[int, Field(ge=0, le=0xFFFFFF)]] = Field(
        min_length=1, max_length=16,
        description="The colors as decimal numbers: red * 65536 + green * 256 + blue.",
        examples=[[16503426, 12572645, 11195384, 10998255]])
    data: str = Field(
        description="Base64 (standard alphabet, with padding) of the pixels, row by row from the top "
        "left. Each pixel is a 4-bit index into `palette`, two pixels per byte, the left one in the high "
        "four bits. Rows are not padded. It holds at least `w * h / 2` bytes, rounded up: "
        "4608 bytes for 96 x 96.",
        json_schema_extra={"contentEncoding": "base64"}, examples=["ABEiMw=="])


class Problem(BaseModel):
    """The watch face only looks at the status code."""

    detail: str


@app.get("/sets/{set_id}/{mood}.json", operation_id="getPicture", summary="One picture of a set",
         response_model=Picture, response_description="The picture",
         responses={404: {"model": Problem, "description": "No such set or picture"}})
def picture(
    set_id: Annotated[str, PathParam(description="The picture code from the watch face settings.",
                                     json_schema_extra={"pattern": SET_ID.pattern}, examples=["anna-1a2b3c4d5e6f"])],
    mood: Annotated[str, PathParam(description="`energetic`: Body Battery 70 or more, `okay`: 35 to 69, "
                                   "`tired`: below 35, `night`: "
                                   "during the sleep time set on the watch (21:00 to 5:00 if it reports none).",
                                   json_schema_extra={"enum": list(MOODS)})],
) -> dict:
    if not SET_ID.match(set_id) or mood not in MOODS:
        raise HTTPException(status_code=404, detail="unknown set or picture")
    path = find_picture(set_id, mood)
    return encode(str(path), path.stat().st_mtime, PICTURE_SIZE)


@app.get("/health", include_in_schema=False)
def health() -> str:
    return "ok"


@app.get("/", response_class=PlainTextResponse, include_in_schema=False)
def root() -> str:
    return "PictureFace picture server\n"


# Where to ask about data on this server, e.g. "name@example.com".
# Shown on the privacy page, and set on the server so it stays out of git.
PRIVACY_CONTACT = os.environ.get("PRIVACY_CONTACT", "").strip()


@app.get("/privacy", response_class=HTMLResponse, include_in_schema=False)
def privacy() -> str:
    if not PRIVACY_CONTACT:
        raise HTTPException(status_code=404)
    page = (Path(__file__).parent / "privacy.html").read_text(encoding="utf-8")
    return page.replace("{{contact}}", html.escape(PRIVACY_CONTACT))


@app.get("/favicon.ico", include_in_schema=False)
def favicon() -> Response:
    return Response(status_code=204)
