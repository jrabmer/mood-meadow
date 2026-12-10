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
  -v /path/to/images:/images:ro --restart unless-stopped pictureface-server
```

Check it: `curl https://your-domain/sets/default/okay.json`

## Watch settings (Connect IQ app on the phone)

- **Pictures:** Custom (from server)
- **Picture server URL:** `https://your-domain` (no trailing path)
- **Picture set name:** `default` (or your folder name)

The watch downloads the four pictures once, shortly after the settings are
saved, and again only if the URL or set name changes.

## Local test without Docker

```sh
pip install -r server/requirements.txt
IMAGES_DIR=./images uvicorn app:app --app-dir server --port 8000
```

In the simulator, turn off Settings > Use Device HTTPS Requirements to use
`http://127.0.0.1:8000`.
