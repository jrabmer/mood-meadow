#!/usr/bin/env python3
"""Write openapi.json, the description of what the watch face needs from a
picture server, from the FastAPI app.

    python3 server/export_openapi.py           # write it
    python3 server/export_openapi.py --check   # fail if it is out of date
"""
import json
import sys
from pathlib import Path

from app import app

OUT = Path(__file__).resolve().parent / "openapi.json"


def spec() -> str:
    doc = app.openapi()
    # FastAPI adds a 422 to everything with parameters; this server answers 404.
    for path in doc["paths"].values():
        for operation in path.values():
            operation["responses"].pop("422", None)
    for name in ("HTTPValidationError", "ValidationError"):
        doc["components"]["schemas"].pop(name, None)
    return json.dumps(doc, indent=2, ensure_ascii=False) + "\n"


if __name__ == "__main__":
    if "--check" in sys.argv[1:]:
        if not OUT.is_file() or OUT.read_text(encoding="utf-8") != spec():
            sys.exit("openapi.json is out of date: run python3 server/export_openapi.py")
        print("openapi.json is up to date")
    else:
        OUT.write_text(spec(), encoding="utf-8")
        print(f"Wrote {OUT}")
