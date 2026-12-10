#!/usr/bin/env python3
"""Phase 2 proof of concept: serve one picture as compact JSON for the watch.

The picture is center-cropped to a square, resized to --size pixels,
reduced to 16 colors and packed as 4-bit palette indexes (2 pixels per byte):

    { "version": 1, "w": 96, "h": 96,
      "palette": [0xRRGGBB, ... 16 colors],
      "data": "<base64>" }

96 x 96 pixels -> 4.6 KB of pixel data, about 6.3 KB of JSON (under the ~8 KB
Background.exit() limit, so no chunks are needed yet).

Usage:
    python tools/poc_server.py [--image path] [--size 96] [--port 8765]

Then set the watch face's "Picture mode" to "Downloaded picture (test)".
The default Picture URL, http://127.0.0.1:8765/image.json, works in the
simulator (turn off Settings > Use Device HTTPS Requirements there). A real
watch needs an HTTPS URL that the phone can reach.
"""
import argparse
import base64
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def default_image() -> Path:
    for folder in (ROOT / "assets" / "private", ROOT / "assets" / "source"):
        if folder.is_dir():
            files = sorted(p for p in folder.iterdir() if p.suffix.lower() in {".png", ".jpg", ".jpeg"})
            if files:
                return files[0]
    raise SystemExit("No image found; pass --image")


def encode(path: Path, size: int) -> dict:
    img = Image.open(path).convert("RGB")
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
    return {"version": 1, "w": size, "h": size, "palette": palette,
            "data": base64.b64encode(packed).decode("ascii")}


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--image", type=Path, help="picture to serve (default: first one in assets/private or assets/source)")
    ap.add_argument("--size", type=int, default=96, help="width/height in pixels (default 96)")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--host", default="127.0.0.1")
    args = ap.parse_args()

    image = args.image or default_image()
    body = json.dumps(encode(image, args.size)).encode("utf-8")
    print(f"Serving {image.name} as {args.size}x{args.size}, 16 colors: {len(body)} bytes of JSON")
    print(f"http://{args.host}:{args.port}/image.json")

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path.split("?")[0] != "/image.json":
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

    ThreadingHTTPServer((args.host, args.port), Handler).serve_forever()


if __name__ == "__main__":
    main()
