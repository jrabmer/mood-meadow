"""Upload page for picture sets, behind a password login.

    GET  /admin                          -> login form, or the list of sets
    POST /admin/login                    -> check the password, set the cookie
    POST /admin/logout
    POST /admin/sets                     -> new set (empty name: random name)
    POST /admin/sets/{set_id}            -> upload one or more of the 4 moods
    POST /admin/sets/{set_id}/delete     -> move the set to IMAGES_DIR/.trash
    GET  /admin/preview/{set_id}/{mood}.png -> the picture as the watch shows it

The page is off (404) unless ADMIN_PASSWORD is set. The login cookie is signed
with a key derived from the password, so changing the password logs everyone
out. After 5 wrong passwords from one address, logins from it are refused for
5 minutes.
"""
import base64
import hashlib
import hmac
import html
import io
import os
import secrets
import shutil
import threading
import time
from pathlib import Path

from fastapi import APIRouter, HTTPException, Request
from fastapi.responses import HTMLResponse, RedirectResponse, Response
from PIL import Image, ImageOps, UnidentifiedImageError
from starlette.datastructures import UploadFile

from pictures import EXTENSIONS, IMAGES_DIR, MOODS, PICTURE_SIZE, SET_ID, encode, find_picture

COOKIE = "pictureface_admin"
SESSION_SECONDS = 7 * 24 * 3600
MAX_UPLOAD_BYTES = int(os.environ.get("MAX_UPLOAD_MB", "25")) * 1024 * 1024
MAX_FAILURES = 5
LOCKOUT_SECONDS = 5 * 60
MOOD_HINTS = {
    "energetic": "high",
    "okay": "medium",
    "tired": "low",
    "night": "sleep time",
}
# Pillow format name -> file extension to store the upload under.
FORMAT_EXT = {"JPEG": ".jpg", "PNG": ".png", "WEBP": ".webp", "GIF": ".gif", "BMP": ".bmp", "MPO": ".jpg"}

router = APIRouter(prefix="/admin", include_in_schema=False)
_failures: dict[str, tuple[int, float]] = {}
_lock = threading.Lock()


def _password() -> str:
    return os.environ.get("ADMIN_PASSWORD", "")


def _key() -> bytes:
    return hashlib.sha256(b"pictureface-session:" + _password().encode()).digest()


def _sign(value: str) -> str:
    return hmac.new(_key(), value.encode(), hashlib.sha256).hexdigest()


def _new_session() -> str:
    expires = str(int(time.time()) + SESSION_SECONDS)
    return expires + "." + _sign(expires)


def logged_in(request: Request) -> bool:
    if not _password():
        return False
    token = request.cookies.get(COOKIE, "")
    expires, _, sig = token.partition(".")
    if not expires.isdigit() or not hmac.compare_digest(sig, _sign(expires)):
        return False
    return int(expires) > time.time()


def _enabled() -> None:
    if not _password():
        raise HTTPException(status_code=404)


def _require_login(request: Request) -> None:
    _enabled()
    if not logged_in(request):
        raise HTTPException(status_code=303, headers={"Location": "/admin"})


def _client(request: Request) -> str:
    return request.client.host if request.client else "?"


def _locked_out(ip: str) -> bool:
    with _lock:
        count, since = _failures.get(ip, (0, 0.0))
        if count >= MAX_FAILURES and time.time() - since < LOCKOUT_SECONDS:
            return True
        if count >= MAX_FAILURES:
            _failures.pop(ip, None)
        return False


def _record_failure(ip: str) -> None:
    with _lock:
        count, _ = _failures.get(ip, (0, 0.0))
        _failures[ip] = (count + 1, time.time())


def _redirect(message: str = "") -> RedirectResponse:
    url = "/admin" + ("?msg=" + message if message else "")
    return RedirectResponse(url, status_code=303)


def _sets() -> list[str]:
    if not IMAGES_DIR.is_dir():
        return []
    return sorted(p.name for p in IMAGES_DIR.iterdir() if p.is_dir() and SET_ID.match(p.name))


def _has_picture(set_id: str, mood: str) -> bool:
    try:
        find_picture(set_id, mood)
        return True
    except HTTPException:
        return False


# ---------------------------------------------------------------- pages

STYLE = """
:root { color-scheme: light dark; --bg:#f6f6f4; --card:#fff; --fg:#1d1d1f; --muted:#6b6b70;
        --line:#e2e2e0; --accent:#3a6df0; --danger:#c62f2f; }
@media (prefers-color-scheme: dark) {
  :root { --bg:#141416; --card:#1e1e21; --fg:#ececee; --muted:#9a9aa0; --line:#2e2e33; }
}
* { box-sizing:border-box; }
body { margin:0; font:15px/1.45 system-ui, sans-serif; background:var(--bg); color:var(--fg); }
main { max-width:880px; margin:0 auto; padding:24px 16px 64px; }
header { display:flex; align-items:center; justify-content:space-between; margin-bottom:20px; }
h1 { font-size:22px; margin:0; } h2 { font-size:18px; margin:0; }
.card { background:var(--card); border:1px solid var(--line); border-radius:12px; padding:16px; margin-bottom:16px; }
.muted { color:var(--muted); font-size:13px; }
.msg { background:var(--card); border-left:4px solid var(--accent); padding:10px 14px; border-radius:6px; margin-bottom:16px; }
.msg.err { border-color:var(--danger); }
input[type=text], input[type=password] { font:inherit; padding:8px 10px; border:1px solid var(--line);
        border-radius:8px; background:var(--bg); color:var(--fg); width:100%; }
button { font:inherit; padding:8px 14px; border:0; border-radius:8px; background:var(--accent); color:#fff; cursor:pointer; }
button.plain { background:transparent; color:var(--muted); border:1px solid var(--line); }
button.danger { background:transparent; color:var(--danger); border:1px solid var(--line); }
.row { display:flex; gap:8px; align-items:center; }
.set-head { display:flex; justify-content:space-between; align-items:center; gap:8px; margin-bottom:12px; }
.moods { display:grid; grid-template-columns:repeat(auto-fill, minmax(190px, 1fr)); gap:12px; }
.mood { border:1px solid var(--line); border-radius:10px; padding:10px; text-align:center; }
.mood img, .mood .empty { width:144px; height:144px; border-radius:50%; image-rendering:pixelated;
        display:block; margin:6px auto 8px; background:#000; object-fit:cover; }
.mood .empty { display:flex; align-items:center; justify-content:center; color:#888; font-size:13px; }
.mood input[type=file] { width:100%; font-size:12px; }
.login { max-width:340px; margin:12vh auto; }
code { background:var(--bg); padding:1px 5px; border-radius:4px; }
"""


def _page(title: str, body: str) -> HTMLResponse:
    doc = f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex">
<title>{html.escape(title)}</title><style>{STYLE}</style></head>
<body><main>{body}</main></body></html>"""
    return HTMLResponse(doc, headers={"Cache-Control": "no-store", "X-Frame-Options": "DENY",
                                      "Referrer-Policy": "same-origin"})


def _login_page(error: str = "") -> HTMLResponse:
    err = f'<div class="msg err">{html.escape(error)}</div>' if error else ""
    return _page("PictureFace login", f"""
<div class="login card">
  <h1>PictureFace</h1>
  <p class="muted">Sign in to upload pictures.</p>
  {err}
  <form method="post" action="/admin/login">
    <input type="password" name="password" placeholder="Password" autofocus required autocomplete="current-password">
    <p><button type="submit" style="width:100%">Sign in</button></p>
  </form>
</div>""")


def _set_card(set_id: str) -> str:
    sid = html.escape(set_id)
    stamp = int(time.time())
    tiles = []
    for mood in MOODS:
        if _has_picture(set_id, mood):
            pic = f'<img src="/admin/preview/{sid}/{mood}.png?t={stamp}" alt="{mood}">'
        else:
            pic = '<div class="empty">no picture</div>'
        tiles.append(f"""
      <div class="mood">
        <strong>{mood}</strong><br><span class="muted">{MOOD_HINTS[mood]}</span>
        {pic}
        <input type="file" name="{mood}" accept="image/*">
      </div>""")
    return f"""
<div class="card">
  <div class="set-head">
    <div><h2>{sid}</h2><span class="muted">Set name for the watch: <code>{sid}</code></span></div>
    <form method="post" action="/admin/sets/{sid}/delete"
          onsubmit="return confirm('Delete the set {sid}? It is moved to the trash folder on the server.')">
      <button class="danger" type="submit">Delete set</button>
    </form>
  </div>
  <form method="post" action="/admin/sets/{sid}" enctype="multipart/form-data">
    <div class="moods">{''.join(tiles)}</div>
    <p class="row"><button type="submit">Upload chosen pictures</button>
      <span class="muted">Only the moods you chose a file for are replaced.</span></p>
  </form>
</div>"""


def _admin_page(message: str) -> HTMLResponse:
    msg = ""
    if message:
        cls = "msg err" if message.startswith("Error") else "msg"
        msg = f'<div class="{cls}">{html.escape(message)}</div>'
    cards = "".join(_set_card(s) for s in _sets()) or '<p class="muted">No sets yet.</p>'
    return _page("PictureFace pictures", f"""
<header><h1>PictureFace pictures</h1>
  <form method="post" action="/admin/logout"><button class="plain" type="submit">Sign out</button></form>
</header>
{msg}
<div class="card">
  <h2>New set</h2>
  <p class="muted">Letters, digits, - and _. Leave it empty for a random, hard-to-guess name
  (anyone who knows a set name can download its pictures).</p>
  <form method="post" action="/admin/sets" class="row">
    <input type="text" name="name" placeholder="e.g. anna-1a2b3c4d5e6f" pattern="[A-Za-z0-9_\\-]{{0,64}}">
    <button type="submit">Create</button>
  </form>
</div>
<p class="muted">The moods follow Body Battery (energetic high, okay medium, tired low);
night is shown during the sleep time set on the watch. Previews show the picture as the watch gets it (96 &times; 96, 16 colors).
The watch only downloads a set again when the server URL or set name changes in its settings,
so to send new pictures to a watch, upload them to a new set and switch the watch to that name.</p>
{cards}""")


# ---------------------------------------------------------------- routes

@router.get("", response_class=HTMLResponse)
def admin_home(request: Request, msg: str = "") -> HTMLResponse:
    _enabled()
    if not logged_in(request):
        return _login_page()
    return _admin_page(msg[:200])


@router.post("/login")
async def login(request: Request) -> Response:
    _enabled()
    ip = _client(request)
    if _locked_out(ip):
        return _login_page("Too many wrong passwords. Try again in a few minutes.")
    form = await request.form()
    given = str(form.get("password", ""))
    if not hmac.compare_digest(given.encode(), _password().encode()):
        _record_failure(ip)
        return _login_page("Wrong password.")
    with _lock:
        _failures.pop(ip, None)
    resp = _redirect()
    resp.set_cookie(COOKIE, _new_session(), max_age=SESSION_SECONDS, httponly=True,
                    samesite="strict", secure=request.url.scheme == "https", path="/admin")
    return resp


@router.post("/logout")
def logout() -> Response:
    resp = _redirect()
    resp.delete_cookie(COOKIE, path="/admin")
    return resp


@router.post("/sets")
async def create_set(request: Request) -> Response:
    _require_login(request)
    form = await request.form()
    name = str(form.get("name", "")).strip() or "set-" + secrets.token_hex(6)
    if not SET_ID.match(name):
        return _redirect("Error: set names may only use letters, digits, - and _ (up to 64).")
    folder = IMAGES_DIR / name
    if folder.exists():
        return _redirect(f"Error: a set named {name} already exists.")
    try:
        folder.mkdir(parents=True)
    except OSError as e:
        return _redirect(f"Error: could not create the set folder ({e.strerror}).")
    return _redirect(f"Created set {name}.")


def _save_upload(folder: Path, mood: str, data: bytes) -> None:
    """Check that data is a picture Pillow can read, then store it as
    <mood>.<ext>, replacing any earlier picture for that mood."""
    try:
        with Image.open(io.BytesIO(data)) as img:
            fmt = img.format
            ImageOps.exif_transpose(img).convert("RGB")
    except (UnidentifiedImageError, OSError, Image.DecompressionBombError) as e:
        raise ValueError(f"{mood}: not a picture the server can read") from e
    ext = FORMAT_EXT.get(fmt or "")
    if ext is None:
        raise ValueError(f"{mood}: format {fmt} is not supported, use JPEG or PNG")
    tmp = folder / f".{mood}.upload"
    tmp.write_bytes(data)
    for old in folder.iterdir():
        if old.is_file() and old.stem == mood and old.suffix.lower() in EXTENSIONS:
            old.unlink()
    tmp.rename(folder / (mood + ext))


@router.post("/sets/{set_id}")
async def upload(set_id: str, request: Request) -> Response:
    _require_login(request)
    folder = IMAGES_DIR / set_id
    if not SET_ID.match(set_id) or not folder.is_dir():
        raise HTTPException(status_code=404)
    form = await request.form()
    done, errors = [], []
    for mood in MOODS:
        item = form.get(mood)
        if not isinstance(item, UploadFile) or not item.filename:
            continue
        data = await item.read(MAX_UPLOAD_BYTES + 1)
        if len(data) > MAX_UPLOAD_BYTES:
            errors.append(f"{mood}: file is larger than {MAX_UPLOAD_BYTES // (1024 * 1024)} MB")
            continue
        try:
            _save_upload(folder, mood, data)
            done.append(mood)
        except ValueError as e:
            errors.append(str(e))
        except OSError as e:
            errors.append(f"{mood}: could not save ({e.strerror})")
    if errors:
        return _redirect("Error: " + "; ".join(errors) + (f". Saved: {', '.join(done)}." if done else ""))
    if not done:
        return _redirect("Error: choose at least one picture first.")
    return _redirect(f"Saved {', '.join(done)} in {set_id}.")


@router.post("/sets/{set_id}/delete")
def delete_set(set_id: str, request: Request) -> Response:
    _require_login(request)
    folder = IMAGES_DIR / set_id
    if not SET_ID.match(set_id) or not folder.is_dir():
        raise HTTPException(status_code=404)
    trash = IMAGES_DIR / ".trash"
    try:
        trash.mkdir(exist_ok=True)
        shutil.move(str(folder), str(trash / f"{set_id}-{time.strftime('%Y%m%d-%H%M%S')}"))
    except OSError as e:
        return _redirect(f"Error: could not delete ({e.strerror}).")
    return _redirect(f"Moved {set_id} to the trash folder.")


@router.get("/preview/{set_id}/{mood}.png")
def preview(set_id: str, mood: str, request: Request) -> Response:
    _require_login(request)
    if not SET_ID.match(set_id) or mood not in MOODS:
        raise HTTPException(status_code=404)
    path = find_picture(set_id, mood)
    pic = encode(str(path), path.stat().st_mtime, PICTURE_SIZE)
    img = Image.frombytes("P", (pic["w"], pic["h"]), _unpack(pic))
    pal = []
    for c in pic["palette"]:
        pal += [(c >> 16) & 255, (c >> 8) & 255, c & 255]
    img.putpalette(pal)
    out = io.BytesIO()
    img.convert("RGB").save(out, "PNG")
    return Response(out.getvalue(), media_type="image/png", headers={"Cache-Control": "private, no-store"})


def _unpack(pic: dict) -> bytes:
    packed = base64.b64decode(pic["data"])
    px = bytearray()
    for b in packed:
        px += bytes((b >> 4, b & 15))
    return bytes(px[: pic["w"] * pic["h"]])
