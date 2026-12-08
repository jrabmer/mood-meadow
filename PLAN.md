# Plan: Custom Picture Watch Face for Garmin Forerunner 165

## Instructions for Claude Code

- Work through the phases in order. Do not start Phase 2 until Phase 1 works on the real watch.
- After each step: build, run in the Connect IQ simulator, fix errors, then commit with a short message.
- Some platform limits below are marked **(verify)**. Check them in the Connect IQ API docs or the SDK device files (`~/.Garmin/ConnectIQ/Devices/fr165/compiler.json`) before relying on them, and update this plan if they differ.
- Ask me before adding device targets other than `fr165`, or before choosing a server framework/hosting for Phase 2.

## Goal

A watch face that shows a custom picture plus time and basic stats, using my own images.

- **Phase 1:** Pictures are bundled into the watch face. Each user picks one in the Connect IQ phone app settings. Optional: rotate pictures by time of day.
- **Phase 2:** Users can supply their own picture through a URL. A small server converts it into compact pixel data, and the watch face downloads it in the background via the phone.

## Target device facts (Forerunner 165)

- Round AMOLED, 390 × 390 px, 65,536 colors, touch
- Watch face memory limit: 131,072 bytes (128 KB)
- Background service memory limit: 65,536 bytes (64 KB)
- No Wi-Fi: all network traffic goes through the Garmin Connect app on the phone via Bluetooth

---

## Phase 0 — Setup

1. Check that the Connect IQ SDK is installed (SDK Manager), the `fr165` device is downloaded, and the VS Code Monkey C extension is present. If any is missing, tell me what to install. Don't try to install GUI tools yourself.
2. Generate a developer key if none exists (`openssl genrsa -out developer_key.pem 4096` then `openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt`). Store it **outside** the repo and add `*.der`/`*.pem` to `.gitignore`.
3. Create a new Watch Face project (`manifest.xml` type `watchface`, product `fr165`), set the minimum API level to what fr165 supports **(verify)**.
4. Set up a build script (`build.sh`) that runs:
   `monkeyc -d fr165 -f monkey.jungle -o bin/PictureFace.prg -y <path-to-key>`
5. Confirm the empty template builds and runs in the simulator.

## Phase 1 — Built-in pictures

### 1.1 Basic layout
- In `onUpdate(dc)`: clear the screen to black, draw the picture centered in the upper/middle area, then time (large), date, steps, heart rate, and battery.
- Data sources: `System.getClockTime()`, `Time.Gregorian.info()`, `ActivityMonitor.getInfo().steps`, `Activity.getActivityInfo().currentHeartRate` (fall back to the last value from `ActivityMonitor.getHeartRateHistory`), `System.getSystemStats().battery`.
- Respect 12/24h from `System.getDeviceSettings().is24Hour`.
- Keep the text readable on a round screen (nothing important in the outer corners).

### 1.2 Image assets
- Create a `assets/source/` folder for original images and `resources/drawables/` for the processed ones.
- Write a script `tools/prepare_images.py` (Pillow) that:
  - crops/resizes each source image to a fixed size (start with ~180 × 180 px; adjust after testing memory),
  - optionally reduces colors (quantize to e.g. 64 colors) to keep size down,
  - saves PNGs into `resources/drawables/`.
- Register each image in `drawables.xml` as a `<bitmap>`. Try `packingFormat` and `dithering` options and compare memory use **(verify the options available for fr165)**.
- Add 3–4 placeholder images I can later replace with my own.

### 1.3 Picture selection setting
- `resources/settings/properties.xml`: number property `ImageIndex` (default 0) and a number property `ImageMode` (0 = fixed picture, 1 = rotate by time of day).
- `resources/settings/settings.xml`: a list setting for each, with entries from `strings.xml`.
- Load **only the selected bitmap** with `WatchUi.loadResource()`, hold a single reference, and release it when switching.
- Implement `onSettingsChanged()` in the App class: reload the picture and call `WatchUi.requestUpdate()`.

### 1.4 Time-of-day mode (optional)
- If `ImageMode == 1`, choose the image by hour (e.g. morning / day / evening / night) and reload only when the slot changes, not every update.

### 1.5 AMOLED always-on / low-power mode
- Implement `onEnterSleep()` / `onExitSleep()`.
- In low-power mode, **do not draw the picture**. Draw only a thin, dim time display. AMOLED watch faces must keep lit pixels very low and avoid static pixels to prevent burn-in **(verify current rule: ~10% lit pixels, shift position periodically)**. Move the time a few pixels every minute.
- Test with the simulator's low-power mode and its burn-in checker.

### 1.6 Memory and performance check
- Use the simulator's memory viewer (File → View Memory) with the largest image selected. Stay well below the 128 KB limit (aim for < 80%).
- If too high: smaller images, fewer colors, or a different packing format.
- Make sure `onUpdate` doesn't allocate new objects or reload resources on every call.

### 1.7 Test on the real watch
- Build the `.prg`, copy to `GARMIN/APPS` over USB.
- I'll check: picture looks right, settings change the picture from the phone, AOD looks fine, battery drain over a day is reasonable.

### 1.8 Prepare for sharing
- Add friends' watch models to the manifest only after I confirm which ones (ask me).
- Export with `monkeyc -e` to produce an `.iq` file for the Connect IQ Store.
- Write store description text and take simulator screenshots.
- **Only my own images may be included**, no copyrighted art of others.

---

## Phase 2 — Downloaded pictures (experimental)

Watch faces can't use `makeImageRequest`. The plan is: background service → `makeWebRequest` (JSON) → custom server sends pre-converted pixel data → watch face decodes and draws it. Treat this as a spike first.

### 2.0 Proof of concept (do this before anything else in Phase 2)
- Add `Background` and `Communications` permissions to the manifest.
- Create a `(:background)` `ServiceDelegate` that, on a temporal event, calls `Communications.makeWebRequest` on a test JSON URL and passes the result back with `Background.exit()`.
- Register with `Background.registerForTemporalEvent()` (minimum interval 5 minutes).
- Receive the data in `onBackgroundData()` in the App class and store it in `Application.Storage`.
- Confirm it works in the simulator **and** on the real watch with the phone connected.
- Find out the real limits: max `Background.exit()` payload size, max `Application.Storage` value size, max web response size, and whether the background process can write to `Application.Storage` directly **(verify all four)**. Write the findings into this file.
- **Stop and report to me** if it turns out to be infeasible.

### 2.1 Image format
Design a compact format based on the limits found in 2.0. Starting proposal:
- Image size ~100 × 100 px (adjust to the limits).
- 16-color palette per image → 4 bits per pixel → ~5 KB raw for 100 × 100.
- Optional simple run-length encoding.
- Transport as base64 strings in JSON, split into chunks if needed:
  `{ "version": 3, "w": 100, "h": 100, "palette": [0xRRGGBB, ...], "chunk": 0, "chunks": 4, "data": "<base64>" }`

### 2.2 Server
- Ask me which framework and hosting I want before building. Default proposal: Python + FastAPI + Pillow in a Docker container behind my existing HTTPS reverse proxy.
- Endpoints:
  - `GET /image/{id}/meta` → `{ version, w, h, chunks }`
  - `GET /image/{id}/chunk/{n}` → one chunk as above
  - A simple upload page or a source-URL field per `id`, so friends can set their picture
- Conversion: crop to square, resize, quantize to 16 colors, encode, cache the result.
- HTTPS is required (the phone app may refuse plain HTTP).
- Keep it simple: per-user random `id` acting as a token, no accounts.

### 2.3 Watch side
- New settings: string property `ServerUrl` and string property `ImageId`, plus `ImageMode` option 2 = "downloaded picture".
- Background flow: fetch `meta`; if `version` changed, fetch chunks one per background run (or several, if limits allow) and store them.
- Foreground: once all chunks are present, decode once into a `BufferedBitmap` (`Graphics.createBufferedBitmap`, API 4+ **(verify)**), then draw that bitmap in `onUpdate`. Never decode inside `onUpdate`.
- Fallback: until the download is complete, or if it fails, show the selected built-in picture.
- Keep within the 64 KB background memory limit: parse JSON and decode the base64 data in small pieces.

### 2.4 Testing
- Simulator: use its background-event trigger and settings editor.
- Real watch: full flow with the phone connected, then with the phone disconnected (must fall back gracefully), then change the picture on the server and confirm it updates.
- Check battery impact over a day with background events enabled.

---

## Done criteria

- **Phase 1:** On my Forerunner 165 the face shows my chosen built-in picture, time, and stats; the picture can be changed in the phone app; AOD mode is burn-in safe; memory stays comfortably under the limit.
- **Phase 2:** A friend can set an image on my server, enter the server URL and ID in the settings, and within a reasonable time see their own picture on the watch, with built-in pictures as a fallback.

---

## Status and findings

### Phase 0 (scaffold done, not yet built)
- Project scaffolded from the SDK 9.3.0 `watchface/simple` template: `manifest.xml` (type `watchface`, product `fr165`), `monkey.jungle`, `source/`, `resources/`.
- `tools/gen_key.sh` creates the developer key in `~/.garmin-keys/` (outside the repo). `.gitignore` excludes `*.der`, `*.pem` and build output.
- `build.sh` runs `monkeyc -d fr165 -f monkey.jungle -o bin/PictureFace.prg -y <key>`. Key path is set with `CIQ_KEY`, compiler path with `MONKEYC`.
- **Not verified yet:** the template hasn't been built or run. The cloud dev container has the SDK compiler, but the `fr165` device files are only available through the SDK Manager with a Garmin login, so `monkeyc` stops with `Invalid device id specified: 'fr165'`.
- `minApiLevel` is set to `5.0.0` provisionally. **(verify)** against `~/.Garmin/ConnectIQ/Devices/fr165/compiler.json`.

### Phase 1 (code written, not yet built or tested)
Written in one go without a compiler or simulator (by request), so expect a first round of compile fixes.
- **1.1 Layout** (`source/PictureFaceView.mc`): date at the top, picture in the middle, time (`FONT_NUMBER_MEDIUM`) below it, then steps / heart rate / battery with small drawn icons. Positions are computed in `onLayout` from screen size and font heights. Heart rate uses `Activity.getActivityInfo().currentHeartRate`, falling back to the newest valid `ActivityMonitor.getHeartRateHistory` sample. 12/24h follows `is24Hour`; there is no AM/PM marker in 12h mode.
- **1.2 Images**: originals in `assets/source/`. `tools/prepare_images.py` center-crops, resizes, masks the corners to black (`--shape rounded|circle|square`, no alpha needed on a black face) and quantizes (`--colors 64`). It also generates `resources/drawables/pictures.xml`, `resources/strings/picture_strings.xml`, `resources/settings/settings.xml` and `source/PictureList.mc`. **Size changed from 180 to 160 px** because 180 px likely doesn't fit between the date and the time on a 390 px screen. Re-run with `--size` to tune.
  - Bitmap options (checked against SDK 9.3.0 `resources.xsd`): `dithering` = `floyd_steinberg|none`, `packingFormat` = `default|png|jpg|yuv` (API 4.0+), plus `automaticPalette` (default true on 16-bit devices, max 256 colors) and `compress`. The script uses `dithering="none"` (it already dithers) and `packingFormat="default"`. `--packing png|jpg|yuv` mostly shrinks the PRG size; compare memory in the simulator.
  - `tools/make_placeholders.py` draws the 4 original placeholder scenes (morning/day/evening/night).
- **1.3 Settings**: `ImageIndex` and `ImageMode` properties with list settings. Only the selected bitmap is loaded; the old reference is cleared before the new one is loaded. `App.onSettingsChanged()` → `view.loadSettings()` + `requestUpdate()`.
- **1.4 Time of day**: `ImageMode == 1` picks a slot by hour (morning 5–10, day 10–17, evening 17–21, night 21–5). Source files named with `morning`/`day`/`evening`/`night` map to their slot. The picture reloads only when the slot changes.
- **1.5 Always-on**: when `onEnterSleep` has been called and `DeviceSettings.requiresBurnInProtection` is true, only a gray `FONT_NUMBER_MILD` time is drawn, moved to one of 8 offsets (up to ±14 px) each minute. Rules from the SDK docs (verified): at most 10% of pixels lit; on "always active v1" devices no pixel may stay lit longer than ~3–4 minutes.
- **1.6 Memory**: settings, time/date strings, steps, battery and history heart rate are refreshed once a minute (or on wake). Each update only re-reads the live heart rate. A 160×160 image at 8 bpp is about 25 KB.
- Not done yet: 1.6 measurement, 1.7 real-watch test, 1.8 (needs your answers on extra devices).

#### Things to check first when testing
1. Compile errors: none of the Monkey C has been through `monkeyc` yet.
2. Whether the picture overlaps the time. The layout assumes `FONT_NUMBER_MEDIUM` is ~60 px tall on fr165. If it overlaps, use a smaller `--size` or move `_statY` / `_dateY` in `onLayout`.
3. The always-on burn-in checker in the simulator (Settings → Display Mode / Low Power).
4. The memory viewer with each picture.
