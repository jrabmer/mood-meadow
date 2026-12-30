# PictureFace picture server

Serves custom picture sets to the watch face. Run it behind your HTTPS reverse
proxy: the watch (through the phone) only fetches over HTTPS.

## Pictures

One folder per set, each with four pictures named after the Body Battery moods:

```
images/
  default/
    energetic.jpg   # high Body Battery
    okay.jpg        # medium
    tired.jpg       # low
    night.jpg       # 21:00-5:00
```

Any common format works; the server crops, resizes and reduces colors itself
and caches the result until a file changes. Set names may use letters, digits,
`-` and `_`. A hard-to-guess set name works as a simple access token.

## Run with Docker

```sh
docker build -t pictureface-server server/
docker run -d --name pictureface -p 8000:8000 \
  -e ADMIN_PASSWORD=change-me \
  -v /path/to/images:/images --restart unless-stopped pictureface-server
```

Check it: `curl https://your-domain/sets/default/okay.json`

## Upload page

Set `ADMIN_PASSWORD` (an environment variable) to turn
on a password-protected page at `https://your-domain/admin`. There you can
create sets (empty name gives a random, hard-to-guess one), upload or replace
any of the four pictures, see each one as the watch will get it, and delete a
set (it is moved to `<images>/.trash/`, not erased). Without the variable the
page answers 404. Changing the password signs everyone out.

The page writes into the pictures folder, so mount it **read-write** (no
`:ro`) and let the container user write there. The container runs as uid
10001, so on the host run `sudo chown -R 10001 /path/to/images`.

Uploads up to 25 MB (`MAX_UPLOAD_MB`), JPEG, PNG, WebP, GIF or BMP. iPhone
HEIC photos are not supported: export them as JPEG first.

## Watch settings (Connect IQ app on the phone)

- **Pictures:** Custom (from server)
- **Picture server URL:** `https://your-domain` (no trailing path)
- **Picture set name:** `default` (or your folder name)

The watch downloads the four pictures once, shortly after the settings are
saved, and again only if the URL or set name changes.

## Local test without Docker

```sh
pip install -r server/requirements.txt
IMAGES_DIR=./images ADMIN_PASSWORD=test uvicorn app:app --app-dir server --port 8000
```

In the simulator, turn off Settings > Use Device HTTPS Requirements to use
`http://127.0.0.1:8000`.
